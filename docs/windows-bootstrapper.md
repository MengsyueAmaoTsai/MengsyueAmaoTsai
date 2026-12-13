# Windows Bootstrapper 使用說明

`Start-Bootstrapper.ps1` 以遠端 GitHub repository 的 `master` branch 為唯一設定來源，下載並覆蓋本機的 Windows Terminal、PowerShell profile 與 Oh My Posh theme。

## 更新內容

| 設定 | 遠端來源 | 本機目的地 |
| --- | --- | --- |
| Windows Terminal | `src/WindowsTerminal/default.json` | `%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json` |
| PowerShell profile | `src/PowerShell/Profiles/Default.ps1` | `%USERPROFILE%\Documents\PowerShell\Microsoft.PowerShell_profile.ps1` |
| VS Code PowerShell profile | `src/PowerShell/Profiles/Default.ps1` | `%USERPROFILE%\Documents\PowerShell\Microsoft.VSCode_profile.ps1` |
| Oh My Posh theme | `src/OhMyPosh/Themes/default.omp.json` | `%USERPROFILE%\Documents\PowerShell\default.omp.json` |

這些本機檔案會被直接覆蓋。下載內容會先寫入暫存檔，通過 JSON 或 PowerShell 語法驗證後才取代現有設定。

Bootstrapper 也會確保下列選用的 Windows services 在執行中。服務不存在就略過；有列出相依時，先把相依寫進服務設定（`sc.exe config <服務> depend=`），讓 Windows 先啟動被相依的服務：

| 服務 | 名稱 | 相依 |
| --- | --- | --- |
| SonarQube | `SonarQube` | `MSSQL$SQLEXPRESS`（SQL Server Express） |
| IIS | `W3SVC` | |
| Azure DevOps Agent | `vstsagent.richill-capital.Default.FUTURESAI-DEV-M` | |

相依只會補上缺的，不會移除既有相依；服務已在執行時也會設定，下次開機生效。被相依的服務不存在，或服務有服務群組相依（`sc.exe` 會整份取代而清掉群組）時，會回報 `[WARN]` 並不修改。

## 執行前準備

- 使用 Windows PowerShell 或 PowerShell 7。
- 確認電腦可以連線至 `raw.githubusercontent.com`。
- 安裝 Windows Terminal 與 Oh My Posh。
- 建議以系統管理員身分開啟 PowerShell，因為 bootstrapper 後續也會設定 Windows services。
- 確認要部署的變更已經 commit 並 push 到遠端 `master`。

Bootstrapper 下載的是遠端內容，不是目前 working tree。只有存在本機但尚未 push 的修改不會被部署。

## 正確使用流程

1. 修改 repository 內的來源設定：

   - `src/WindowsTerminal/default.json`
   - `src/PowerShell/Profiles/Default.ps1`
   - `src/OhMyPosh/Themes/default.omp.json`

2. Commit 並 push 到遠端 `master`：

   ```powershell
   git add src/WindowsTerminal/default.json `
       src/PowerShell/Profiles/Default.ps1 `
       src/OhMyPosh/Themes/default.omp.json
   git commit -m "Update Windows environment settings"
   git push origin master
   ```

3. 從 repository 根目錄執行 bootstrapper：

   ```powershell
   Set-Location C:\Users\mengs\source\repos\MengsyueAmaoTsai
   & .\src\Bootstrappers\Windows\Start-Bootstrapper.ps1
   ```

4. 確認各區段顯示成功狀態：

   ```text
   Windows workstation bootstrap
   --------------------------------

   :: Settings
     [OK] Windows Terminal settings updated
     [OK] PowerShell profiles updated
     [OK] Oh My Posh theme updated

   :: Services and agents
     [OK] Gpg4win installed
     [OK] GPG agent running
     [OK] SSH agent already running
     [OK] SonarQube dependencies already configured
     [OK] SonarQube already running

   :: Git
     [OK] Global settings configured

   :: Complete
     [OK] Bootstrap completed successfully
   ```

   `[SKIP]` 表示選用元件未安裝或略過，不視為錯誤；`[WARN]` 表示需要留意但 bootstrapper 可以繼續。

5. 關閉目前的 Windows Terminal 或 VS Code terminal，重新開啟新的 terminal session。

PowerShell profile 只會在新的 session 啟動時載入，因此執行 bootstrapper 的既有 prompt 不一定會立即改變。

## 登入時自動執行

以系統管理員身分執行 `scripts\Install-Bootstrapper.ps1`，會把 `src\Bootstrappers\Windows` 複製到 `C:\Bootstrapper`，並建立排程工作 `\MengsyueAmaoTsai\Bootstrapper`：登入時以最高權限執行 `C:\Bootstrapper\Start-Bootstrapper.ps1`。

```powershell
& .\scripts\Install-Bootstrapper.ps1
```

遠端設定檔每次執行都從 `master` 下載，但 `Start-Bootstrapper.ps1` 與模組本身是 `C:\Bootstrapper` 裡的複本。修改了這兩者（例如 `$managedServices` 或模組函式）之後，要重新執行 `Install-Bootstrapper.ps1` 才會套用到排程工作。

## 驗證安裝結果

確認三個主要目的檔案存在：

```powershell
$terminalSettings = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
$powerShellProfile = "$env:USERPROFILE\Documents\PowerShell\Microsoft.PowerShell_profile.ps1"
$ohMyPoshTheme = "$env:USERPROFILE\Documents\PowerShell\default.omp.json"

Test-Path $terminalSettings
Test-Path $powerShellProfile
Test-Path $ohMyPoshTheme
```

在新的 PowerShell session 確認實際載入的 theme：

```powershell
$env:POSH_THEME
oh-my-posh debug --config "$env:USERPROFILE\Documents\PowerShell\default.omp.json" --plain
```

`$env:POSH_THEME` 應指向：

```text
C:\Users\<使用者名稱>\Documents\PowerShell\default.omp.json
```

## 常見問題

### 修改後仍然下載舊內容

先確認變更已 push 到遠端 `master`，而不只是完成本機 commit：

```powershell
git status -sb
git log -1 --oneline
git ls-remote origin refs/heads/master
```

本機 `HEAD` 與遠端 `master` 應指向相同 commit。

### Theme 檔案已更新，但畫面沒有改變

完全關閉並重新開啟 Windows Terminal。VS Code 則關閉現有 integrated terminal，或執行 `Developer: Reload Window`。

接著確認 `$env:POSH_THEME` 指向 `default.omp.json`，並使用 `oh-my-posh debug` 檢查 render 結果。

### Terminal-Icons 顯示 CLIXML 或 dictionary entry 警告

Terminal-Icons 0.11.0 會在匯入時重寫 `%APPDATA%\powershell\Community\Terminal-Icons` 內的共用 CLIXML 快取。若 Windows Terminal 與 VS Code 同時啟動多個 PowerShell process，未序列化的寫入可能使 XML 損壞。

Repository 管理的 profile 會使用跨 process mutex 序列化 Terminal-Icons 匯入；若已存在損壞的 XML，則先將整個快取目錄改名保留，再由模組重建。部署 profile 更新後，請關閉並重新開啟 Windows Terminal 與 VS Code integrated terminal。

### Bootstrapper 執行到一半停止

Bootstrapper 使用停止於錯誤的執行模式。任何下載、驗證、檔案寫入或 Windows service 設定失敗時，後續步驟都不會繼續。請處理畫面上顯示的第一個錯誤後重新執行。

### SonarQube 開機後自己停止

SonarQube 的資料庫是本機 SQL Server Express（`127.0.0.1:1433`）。SQL Server Express 是「自動（延遲啟動）」，開機後兩分多鐘才接受連線；SonarQube 若先啟動，Web Server 連不上資料庫就會停止，`C:\sonarqube\logs\web.log` 會出現 `Fail to connect to database` 與 `Connection refused`。

Bootstrapper 會把 `MSSQL$SQLEXPRESS` 設為 SonarQube 的相依，之後 Windows 會先啟動 SQL Server。確認相依已設定：

```powershell
sc.exe qc SonarQube
```

`DEPENDENCIES` 應列出 `MSSQL$SQLEXPRESS`。設定相依之後，要停止 SQL Server 得先停止 SonarQube，或使用 `Stop-Service 'MSSQL$SQLEXPRESS' -Force` 一併停止。

### PowerShell 阻擋 script 執行

可以在不修改永久 execution policy 的情況下執行：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\src\Bootstrappers\Windows\Start-Bootstrapper.ps1
```

## 專案結構

Bootstrapper 的邏輯集中在 `MengsyueAmaoTsai.Bootstrap` 模組，`Start-Bootstrapper.ps1` 只負責宣告資料與編排流程：

```text
src/Bootstrappers/Windows/
  Start-Bootstrapper.ps1                    入口：設定資料表 + 流程編排
  MengsyueAmaoTsai.Bootstrap/
    MengsyueAmaoTsai.Bootstrap.psd1         manifest
    MengsyueAmaoTsai.Bootstrap.psm1         載入 Private/ 與 Public/
    Public/                                 對外函式（8 個）
    Private/                                模組內部函式
```

模組與入口腳本同層，因此 repository 內與部署到 `C:\Bootstrapper` 之後都是同一條匯入路徑。

新增一個遠端設定檔或選用服務時，只需要在 `Start-Bootstrapper.ps1` 的 `$remoteConfigFiles` 或 `$managedServices` 加一筆資料，不需要新增腳本。服務必須在其他服務之後啟動時，在該筆資料加上 `DependsOn = @('<服務名稱>')`。

## 開發與驗證

Commit 之前在本機跑與 CI 完全相同的兩支腳本：

```powershell
.\build\Invoke-Analyzer.ps1   # PSScriptAnalyzer，任何 finding 都會失敗
.\build\Invoke-Tests.ps1      # Pester，結果輸出到 artifacts\testResults.xml
```

規則例外集中在 `PSScriptAnalyzerSettings.psd1`，每一條都附有理由。

GitHub Actions 的 `CI` workflow 會在 push、pull request 與手動觸發時於 `windows-latest` 執行同樣的兩個步驟，並把 Pester 結果上傳為 artifact。

## 安全說明

Bootstrapper 會覆蓋本機設定，而且下載的 PowerShell profile 會在之後的 terminal session 執行。執行前應確認 repository、branch 與最新 commit 都是可信任的內容。
