BeforeAll {
    $manifestPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'src\Bootstrappers\Windows\MengsyueAmaoTsai.Bootstrap\MengsyueAmaoTsai.Bootstrap.psd1'
    Import-Module $manifestPath -Force
}

AfterAll {
    Remove-Module MengsyueAmaoTsai.Bootstrap -Force -ErrorAction SilentlyContinue
}

Describe 'Assert-NativeCommandSuccess' {

    It '離開碼為 0 時不 throw' {
        InModuleScope MengsyueAmaoTsai.Bootstrap {
            { Assert-NativeCommandSuccess -Activity 'winget install' -ExitCode 0 } | Should -Not -Throw
        }
    }

    It '離開碼非 0 時 throw 並帶出動作與離開碼' {
        InModuleScope MengsyueAmaoTsai.Bootstrap {
            { Assert-NativeCommandSuccess -Activity 'winget install' -ExitCode 3 } |
                Should -Throw '*winget install failed. ExitCode=3*'
        }
    }
}

Describe 'Add-ServiceDependency' {

    BeforeEach {
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap Write-BootstrapperStatus { }
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap sc.exe { $global:LASTEXITCODE = 0 }
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap Get-Service { [pscustomobject]@{ Name = $Name; Status = 'Running' } }
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap Get-ItemProperty { [pscustomobject]@{ DependOnService = @('Existing') } }
    }

    It '從服務的 registry key 讀取既有相依' {
        InModuleScope MengsyueAmaoTsai.Bootstrap {
            Add-ServiceDependency -Name 'Sonar' -DisplayName 'SonarQube' -DependsOn 'Existing'
        }

        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap Get-ItemProperty -Times 1 -Exactly `
            -ParameterFilter { $LiteralPath -eq 'HKLM:\SYSTEM\CurrentControlSet\Services\Sonar' }
    }

    It '相依都已設定時回報 OK 且不呼叫 sc.exe' {
        InModuleScope MengsyueAmaoTsai.Bootstrap {
            Add-ServiceDependency -Name 'Sonar' -DisplayName 'SonarQube' -DependsOn 'EXISTING'
        }

        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap sc.exe -Times 0 -Exactly
        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap Write-BootstrapperStatus -Times 1 -Exactly `
            -ParameterFilter { $Level -eq 'OK' -and $Message -eq 'SonarQube dependencies already configured' }
    }

    It '補上缺的相依並保留既有相依' {
        InModuleScope MengsyueAmaoTsai.Bootstrap {
            Add-ServiceDependency -Name 'Sonar' -DisplayName 'SonarQube' -DependsOn 'Existing', 'MSSQL$SQLEXPRESS'
        }

        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap sc.exe -Times 1 -Exactly `
            -ParameterFilter { ($args -join ' ') -eq 'config Sonar depend= Existing/MSSQL$SQLEXPRESS' }
        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap Write-BootstrapperStatus -Times 1 -Exactly `
            -ParameterFilter { $Level -eq 'OK' -and $Message -eq 'SonarQube now depends on MSSQL$SQLEXPRESS' }
    }

    It '沒有既有相依時只設定指定的相依' {
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap Get-ItemProperty { [pscustomobject]@{ ImagePath = 'sonar.exe' } }

        InModuleScope MengsyueAmaoTsai.Bootstrap {
            Add-ServiceDependency -Name 'Sonar' -DisplayName 'SonarQube' -DependsOn 'Database'
        }

        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap sc.exe -Times 1 -Exactly `
            -ParameterFilter { ($args -join ' ') -eq 'config Sonar depend= Database' }
    }

    It '被相依的服務不存在時回報 WARN 且不呼叫 sc.exe' {
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap Get-Service { $null } -ParameterFilter { $Name -eq 'Absent' }

        InModuleScope MengsyueAmaoTsai.Bootstrap {
            Add-ServiceDependency -Name 'Sonar' -DisplayName 'SonarQube' -DependsOn 'Absent'
        }

        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap sc.exe -Times 0 -Exactly
        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap Write-BootstrapperStatus -Times 1 -Exactly `
            -ParameterFilter { $Level -eq 'WARN' -and $Message -eq 'SonarQube dependency not found' -and $Detail -contains 'Absent' }
    }

    It '有服務群組相依時回報 WARN 且不修改，避免群組被清掉' {
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap Get-ItemProperty {
            [pscustomobject]@{ DependOnService = @('Existing'); DependOnGroup = @('NetworkProvider') }
        }

        InModuleScope MengsyueAmaoTsai.Bootstrap {
            Add-ServiceDependency -Name 'Sonar' -DisplayName 'SonarQube' -DependsOn 'Database'
        }

        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap sc.exe -Times 0 -Exactly
        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap Write-BootstrapperStatus -Times 1 -Exactly `
            -ParameterFilter { $Level -eq 'WARN' -and $Detail -contains 'Database' }
    }

    It 'sc.exe 回傳非 0 時 throw' {
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap sc.exe { $global:LASTEXITCODE = 5 }

        {
            InModuleScope MengsyueAmaoTsai.Bootstrap {
                Add-ServiceDependency -Name 'Sonar' -DisplayName 'SonarQube' -DependsOn 'Database'
            }
        } | Should -Throw '*Configure SonarQube dependencies failed. ExitCode=5*'
    }

    It '-WhatIf 不呼叫 sc.exe' {
        InModuleScope MengsyueAmaoTsai.Bootstrap {
            Add-ServiceDependency -Name 'Sonar' -DisplayName 'SonarQube' -DependsOn 'Database' -WhatIf
        }

        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap sc.exe -Times 0 -Exactly
    }
}

Describe 'Set-GitGlobalConfiguration' {

    BeforeEach {
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap Write-BootstrapperStatus { }
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap git { $global:LASTEXITCODE = 0 }
    }

    It '每個設定各呼叫一次 git config' {
        Set-GitGlobalConfiguration -Setting ([ordered]@{ 'color.ui' = 'auto'; 'core.autocrlf' = 'true' })

        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap git -Times 2 -Exactly
    }

    It '以 --global 套用名稱與值' {
        Set-GitGlobalConfiguration -Setting ([ordered]@{ 'color.ui' = 'auto' })

        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap git -Times 1 -Exactly `
            -ParameterFilter { $args -contains '--global' -and $args -contains 'color.ui' -and $args -contains 'auto' }
    }

    It 'git 回傳非 0 時 throw' {
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap git { $global:LASTEXITCODE = 128 }

        { Set-GitGlobalConfiguration -Setting ([ordered]@{ 'color.ui' = 'auto' }) } |
            Should -Throw "*Configure Git setting 'color.ui' failed. ExitCode=128*"
    }

    It '-WhatIf 不呼叫 git' {
        Set-GitGlobalConfiguration -Setting ([ordered]@{ 'color.ui' = 'auto' }) -WhatIf

        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap git -Times 0 -Exactly
    }
}

Describe 'Initialize-SshAgent 的提早結束路徑' {

    BeforeEach {
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap Write-BootstrapperStatus { }
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap Start-Service { }
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap Set-Service { }
    }

    It '服務不存在時回報 SKIP' {
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap Get-Service { $null }

        Initialize-SshAgent -ServiceName 'absent-agent' -KeyPath 'C:\does\not\exist\id_rsa'

        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap Write-BootstrapperStatus -Times 1 -Exactly `
            -ParameterFilter { $Level -eq 'SKIP' }
        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap Start-Service -Times 0 -Exactly
    }

    It '服務在執行但金鑰不存在時回報 WARN 並附上路徑' {
        Mock -ModuleName MengsyueAmaoTsai.Bootstrap Get-Service { [pscustomobject]@{ Status = 'Running'; StartType = 'Manual' } }

        Initialize-SshAgent -ServiceName 'ssh-agent' -KeyPath 'C:\does\not\exist\id_rsa'

        Should -Invoke -ModuleName MengsyueAmaoTsai.Bootstrap Write-BootstrapperStatus -Times 1 -Exactly `
            -ParameterFilter { $Level -eq 'WARN' -and $Detail -contains 'C:\does\not\exist\id_rsa' }
    }
}
