$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $PSCommandPath + '"')
    exit
}

try {
    $appRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    if ((Split-Path $appRoot -Leaf) -ne 'web') { throw 'Expected this script under web\<project>\<folder>.' }
    $envRoot = Join-Path (Split-Path $appRoot -Parent) 'env'
    $relativePath = $PSScriptRoot.Substring($appRoot.Length).TrimStart([char[]]'\/')
    $targetDir = Join-Path $envRoot $relativePath
    $projectEnv = Join-Path $PSScriptRoot '.env'
    $targetEnv = Join-Path $targetDir '.env'
    $item = Get-Item -LiteralPath $projectEnv -Force -ErrorAction SilentlyContinue
    if ($item -and $item.LinkType) { throw 'A link already exists at the project .env path.' }
    New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
    $moved = $false
    if (-not (Test-Path -LiteralPath $targetEnv)) {
        if (-not $item -or $item.PSIsContainer) { throw 'Project .env file not found.' }
        Move-Item -LiteralPath $projectEnv -Destination $targetEnv
        $moved = $true
    } elseif ($item) { throw '.env exists in both locations. Check them before continuing.' }
    try { New-Item -ItemType SymbolicLink -Path $projectEnv -Target $targetEnv | Out-Null }
    catch { if ($moved) { Move-Item -LiteralPath $targetEnv -Destination $projectEnv }; throw }
    Write-Host "Done. Project .env links to: $targetEnv"
} catch { Write-Host ('Error: ' + $_.Exception.Message) -ForegroundColor Red }
Read-Host 'Press Enter to close'
