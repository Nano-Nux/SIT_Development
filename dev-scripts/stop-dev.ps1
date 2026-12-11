#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$rootDir = Split-Path -Parent $PSScriptRoot
. (Join-Path $rootDir 'scripts/dev-windows.ps1')

$paths = Get-SitDevPaths $rootDir
New-Item -ItemType Directory -Path $paths.StateDir -Force | Out-Null
$lock = Open-SitDevLock $paths.LockFile
if (-not $lock) {
    Write-Host 'Waiting for the PowerShell launcher to stop its apps...'
}
for ($attempt = 0; -not $lock -and $attempt -lt 120; $attempt++) {
    [System.IO.File]::WriteAllText($paths.StopFile, 'stop')
    Start-Sleep -Seconds 1
    $lock = Open-SitDevLock $paths.LockFile
}
if (-not $lock) { throw 'The PowerShell launcher did not stop. Press Ctrl+C in its terminal and try again.' }

try {
    Stop-SitDevApps @(Read-SitDevApps $paths.AppsFile)
    foreach ($file in @($paths.AppsFile, $paths.StopFile)) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }

    if (Get-NetTCPConnection -State Listen -LocalPort @(3000, 5000) -ErrorAction SilentlyContinue) {
        throw 'A process still owns port 3000 or 5000. Stop it in its original terminal before stopping Docker services.'
    }
    Assert-SitDocker $paths
    Invoke-SitCompose $paths @('stop')
    Write-Host 'Development apps and Docker services stopped. Data volumes preserved.'
} finally {
    $lock.Dispose()
}
