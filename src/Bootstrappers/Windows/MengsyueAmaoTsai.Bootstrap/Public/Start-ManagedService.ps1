<#
.SYNOPSIS
    服務存在就確保它在執行中，不存在則跳過。

.DESCRIPTION
    只處理「選用服務，有就啟動」這一種情境。Gpg 與 SshAgent 需要安裝、設定與金鑰載入，
    邏輯本質不同，因此各自有獨立的函式。

    有 DependsOn 時，啟動前先確保服務相依這些服務，讓 Windows 先把它們啟動。服務已在執行時也會設定，
    下次開機才會生效。例如 SonarQube 連的 SQL Server Express 是延遲啟動，沒有相依的話開機時
    SonarQube 會比 SQL Server 早啟動，連不上資料庫就自己停止。
#>
function Start-ManagedService {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string]$DisplayName,

        [string[]]$DependsOn = @()
    )

    $service = Get-Service -Name $Name -ErrorAction SilentlyContinue

    if ($null -eq $service) {
        Write-BootstrapperStatus -Level SKIP -Message "$DisplayName service not found"
        return
    }

    if ($DependsOn.Count -gt 0) {
        Add-ServiceDependency -Name $Name -DisplayName $DisplayName -DependsOn $DependsOn
    }

    if ($service.Status -eq 'Running') {
        Write-BootstrapperStatus -Level OK -Message "$DisplayName already running"
        return
    }

    Write-BootstrapperStatus -Level INFO -Message "Starting $DisplayName"

    if ($PSCmdlet.ShouldProcess($Name, 'Start service')) {
        Start-Service -Name $Name
        Write-BootstrapperStatus -Level OK -Message "$DisplayName started"
    }
}
