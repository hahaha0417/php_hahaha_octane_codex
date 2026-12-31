[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('help', 'setup', 'list', 'start')]
    [string]$Action = 'help',
    [ValidateSet('jira', 'redmine', 'trello', 'github', 'gitlab', 'mysql', 'mariadb', 'sqlserver', 'redis', 'memcached')]
    [string]$Service,
    [string]$Profile = 'default',
    [string[]]$Use,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
if (-not $IsWindows) { throw '此工具需要 Windows 和 PowerShell 7。' }

# Values are always entered interactively and stored as DPAPI-protected SecureStrings.
$definitions = @{
    jira = @(@('JIRA_URL', 'Jira 網址', $true, $false), @('JIRA_EMAIL', '帳號信箱', $true, $false), @('JIRA_API_TOKEN', 'API token', $true, $true))
    redmine = @(@('REDMINE_URL', 'Redmine 網址', $true, $false), @('REDMINE_API_KEY', 'API key', $true, $true))
    trello = @(@('TRELLO_API_KEY', 'API key', $true, $true), @('TRELLO_TOKEN', 'Token', $true, $true))
    github = @(@('GH_TOKEN', 'GitHub token', $true, $true))
    gitlab = @(@('GITLAB_HOST', 'GitLab 主機（gitlab.com 可留空）', $false, $false), @('GITLAB_TOKEN', 'GitLab token', $true, $true))
    mysql = @(@('MYSQL_HOST', '主機（預設 127.0.0.1）', $false, $false), @('MYSQL_PORT', '連接埠（預設 3306）', $false, $false), @('MYSQL_DATABASE', '資料庫', $true, $false), @('MYSQL_USER', '帳號', $true, $false), @('MYSQL_PASSWORD', '密碼（允許空白）', $false, $true), @('MYSQL_SOCKET', 'Socket（選填）', $false, $false))
    mariadb = @(@('MARIADB_HOST', '主機（預設 127.0.0.1）', $false, $false), @('MARIADB_PORT', '連接埠（預設 3306）', $false, $false), @('MARIADB_DATABASE', '資料庫', $true, $false), @('MARIADB_USER', '帳號', $true, $false), @('MARIADB_PASSWORD', '密碼（允許空白）', $false, $true), @('MARIADB_SOCKET', 'Socket（選填）', $false, $false), @('MARIADB_SSL_CA', 'TLS CA 檔案（選填）', $false, $false))
    sqlserver = @(@('SQLSERVER_SERVER', 'SQL Server 主機', $true, $false), @('SQLSERVER_DATABASE', '資料庫', $true, $false), @('SQLSERVER_AUTH', '驗證類型 sql 或 windows（預設 sql）', $false, $false), @('SQLSERVER_USER', 'SQL 帳號（Windows 驗證可留空）', $false, $false), @('SQLSERVER_PASSWORD', 'SQL 密碼（Windows 驗證可留空）', $false, $true))
    redis = @(@('REDIS_HOST', '主機（預設 127.0.0.1）', $false, $false), @('REDIS_PORT', '連接埠（預設 6379）', $false, $false), @('REDIS_DB', '資料庫編號（預設 0）', $false, $false), @('REDIS_USERNAME', 'ACL 帳號（選填）', $false, $false), @('REDIS_PASSWORD', '密碼（選填）', $false, $true), @('REDIS_TLS', '遠端 TLS：填 1（本機可留空）', $false, $false), @('REDIS_TLS_CA', 'TLS CA 檔案（選填）', $false, $false))
    memcached = @(@('MEMCACHED_HOST', '主機（預設 127.0.0.1）', $false, $false), @('MEMCACHED_PORT', '連接埠（預設 11211）', $false, $false), @('MEMCACHED_TLS', '遠端 TLS：填 1（本機可留空）', $false, $false), @('MEMCACHED_TLS_CA', 'TLS CA 檔案（選填）', $false, $false))
}

function Get-VaultFile([string]$ServiceName, [string]$ProfileName) {
    if (-not $definitions.ContainsKey($ServiceName)) { throw "不支援的服務：$ServiceName" }
    if ($ProfileName -notmatch '^[a-zA-Z0-9][a-zA-Z0-9_-]{0,49}$') { throw '設定名稱只能包含英數字、底線和連字號。' }
    Join-Path (Join-Path $env:LOCALAPPDATA 'CodexSkillVault') "$ServiceName--$ProfileName.xml"
}

if ($Action -eq 'help') {
    @'
用法：
  & .\codex-tools\codex-vault.ps1 setup -Service jira -Profile work
  & .\codex-tools\codex-vault.ps1 list
  & .\codex-tools\codex-vault.ps1 start -Use 'jira:work','redmine:work'

支援：jira、redmine、trello、github、gitlab、mysql、mariadb、sqlserver、redis、memcached。
設定名稱可用來區分 work、personal 等帳號。更新現有設定時加入 -Force。
設定檔使用 Windows DPAPI 加密，只能由同一台電腦上的同一 Windows 帳號解密。
'@ | Write-Output
    return
}

if ($Action -eq 'setup') {
    if (-not $Service) { throw '請使用 -Service 指定服務。' }
    $file = Get-VaultFile $Service $Profile
    if ((Test-Path -LiteralPath $file) -and -not $Force) { throw '設定已存在；若要覆寫，請明確加入 -Force。' }
    $values = [ordered]@{}
    foreach ($field in $definitions[$Service]) {
        $name, $label, $required, $hidden = $field
        if ($hidden) {
            $secret = Read-Host "$label" -AsSecureString
            if ($required -and $secret.Length -eq 0) { throw "$label 不能為空。" }
            if ($secret.Length -gt 0) { $values[$name] = $secret }
        } else {
            $inputValue = Read-Host "$label"
            if ($required -and [string]::IsNullOrWhiteSpace($inputValue)) { throw "$label 不能為空。" }
            if (-not [string]::IsNullOrWhiteSpace($inputValue)) { $values[$name] = ConvertTo-SecureString $inputValue -AsPlainText -Force }
        }
    }
    $directory = Split-Path -Parent $file
    New-Item -ItemType Directory -Force -Path $directory | Out-Null
    $values | Export-Clixml -LiteralPath $file -Force
    Write-Output "已儲存設定：${Service}:${Profile}"
    return
}

if ($Action -eq 'list') {
    $directory = Join-Path $env:LOCALAPPDATA 'CodexSkillVault'
    if (-not (Test-Path -LiteralPath $directory)) { Write-Output '尚無設定。'; return }
    $files = @(Get-ChildItem -LiteralPath $directory -Filter '*.xml' -File)
    if ($files.Count -eq 0) { Write-Output '尚無設定。'; return }
    foreach ($file in $files) {
        if ($file.BaseName -match '^([a-z]+)--([a-zA-Z0-9][a-zA-Z0-9_-]{0,49})$') { Write-Output "$($Matches[1]):$($Matches[2])" }
    }
    return
}

if (-not $Use -or $Use.Count -eq 0) { throw '請使用 -Use 指定一組以上設定，例如 jira:work,redmine:work。' }
$pending = [ordered]@{}
$selectedNames = @{}
foreach ($selection in $Use) {
    if ($selection -notmatch '^([a-z]+):([a-zA-Z0-9][a-zA-Z0-9_-]{0,49})$') { throw "設定格式錯誤：$selection" }
    $serviceName, $profileName = $Matches[1], $Matches[2]
    $file = Get-VaultFile $serviceName $profileName
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "找不到設定：$selection" }
    $values = Import-Clixml -LiteralPath $file
    if ($values -isnot [System.Collections.IDictionary]) { throw "設定格式錯誤：$selection" }
    $allowedNames = @($definitions[$serviceName] | ForEach-Object { $_[0] })
    foreach ($name in $allowedNames) {
        if ($selectedNames.ContainsKey($name)) { throw "設定包含重複的環境變數：$name" }
        $selectedNames[$name] = $true
    }
    foreach ($name in $values.Keys) {
        if ($name -notin $allowedNames -or $values[$name] -isnot [securestring]) { throw "設定包含無效欄位：$selection" }
        $pending[$name] = $values[$name]
    }
}
if (-not (Get-Command codex -ErrorAction SilentlyContinue)) { throw '找不到 codex 指令。' }
$original = @{}
try {
    foreach ($name in $selectedNames.Keys) {
        $original[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
        Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue
    }
    foreach ($name in $pending.Keys) {
        $plain = [System.Net.NetworkCredential]::new('', $pending[$name]).Password
        [Environment]::SetEnvironmentVariable($name, $plain, 'Process')
        $plain = $null
    }
    Write-Output '正在啟動 Codex；請勿要求它顯示環境變數或密碼。'
    & codex
} finally {
    foreach ($name in $original.Keys) {
        if ($null -eq $original[$name]) { Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue }
        else { [Environment]::SetEnvironmentVariable($name, $original[$name], 'Process') }
    }
    $plain = $null
}
