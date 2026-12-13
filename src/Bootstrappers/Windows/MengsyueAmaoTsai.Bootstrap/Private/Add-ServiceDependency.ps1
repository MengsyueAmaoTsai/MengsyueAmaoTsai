<#
.SYNOPSIS
    確保服務相依指定的服務：只補上缺的，不移除既有相依。

.DESCRIPTION
    設定相依後，不論是開機自動啟動還是 Start-Service，Windows 都會先啟動被相依的服務。

    相依清單從 registry 的 DependOnService / DependOnGroup 讀取，這兩個值就是 sc.exe config 寫入的內容。
    sc.exe 的 depend= 會整份取代清單，服務群組也會被一起清掉，因此服務有群組相依時回報 WARN 並不修改。
    被相依的服務不存在時回報 WARN 並略過，避免設定之後這個服務反而無法啟動。
#>
function Add-ServiceDependency {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string]$DisplayName,

        [Parameter(Mandatory)]
        [string[]]$DependsOn
    )

    $serviceKey = Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"

    # 值不存在時沒有對應的 property，StrictMode 下不能直接 .DependOnService。
    $currentDependencies = @($serviceKey.PSObject.Properties | Where-Object Name -EQ 'DependOnService' | ForEach-Object { $_.Value } | Where-Object { $_ })
    $groupDependencies = @($serviceKey.PSObject.Properties | Where-Object Name -EQ 'DependOnGroup' | ForEach-Object { $_.Value } | Where-Object { $_ })

    $unconfiguredDependencies = @($DependsOn | Where-Object { $_ -notin $currentDependencies })

    if ($unconfiguredDependencies.Count -eq 0) {
        Write-BootstrapperStatus -Level OK -Message "$DisplayName dependencies already configured"
        return
    }

    if ($groupDependencies.Count -gt 0) {
        Write-BootstrapperStatus -Level WARN -Message "$DisplayName has service group dependencies; configure dependencies manually" `
            -Detail $unconfiguredDependencies
        return
    }

    $dependenciesToAdd = @(
        foreach ($dependency in $unconfiguredDependencies) {
            if (Get-Service -Name $dependency -ErrorAction SilentlyContinue) {
                $dependency
            }
            else {
                Write-BootstrapperStatus -Level WARN -Message "$DisplayName dependency not found" -Detail $dependency
            }
        }
    )

    if ($dependenciesToAdd.Count -eq 0) {
        return
    }

    $dependencyList = @($currentDependencies + $dependenciesToAdd) -join '/'

    if ($PSCmdlet.ShouldProcess($Name, "Set service dependencies to $dependencyList")) {
        sc.exe config $Name depend= $dependencyList | Out-Null
        Assert-NativeCommandSuccess -Activity "Configure $DisplayName dependencies" -ExitCode $LASTEXITCODE
        Write-BootstrapperStatus -Level OK -Message "$DisplayName now depends on $($dependenciesToAdd -join ', ')"
    }
}
