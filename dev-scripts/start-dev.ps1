#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$rootDir = Split-Path -Parent $PSScriptRoot
. (Join-Path $rootDir 'scripts/dev-windows.ps1')

$paths = Get-SitDevPaths $rootDir
New-Item -ItemType Directory -Path $paths.StateDir -Force | Out-Null
$lock = Open-SitDevLock $paths.LockFile
if (-not $lock) { throw 'A PowerShell development launch or stop is already in progress.' }

$apps = @()
$ownsState = $false

function Start-SitApp {
    param([string]$Name, [string]$WorkingDirectory, [string]$CommandLine)

    $process = Start-Process -FilePath $env:ComSpec -ArgumentList @('/d', '/c', $CommandLine) `
        -WorkingDirectory $WorkingDirectory -NoNewWindow -PassThru
    try {
        $startedAt = $process.StartTime
    } catch {
        if (-not $process.HasExited) { throw }
        $startedAt = $null
    }
    if ($process.HasExited -or -not $startedAt) { throw "$Name exited during startup. Check the output above." }
    [pscustomobject]@{
        Name = $Name
        Id = $process.Id
        StartTicks = [string]$startedAt.ToUniversalTime().Ticks
    }
}

function Assert-SitRunning {
    if (Test-Path -LiteralPath $paths.StopFile) {
        throw [System.OperationCanceledException]::new('Development shutdown requested.')
    }
    foreach ($app in $apps) {
        if (-not (Get-SitRecordedProcess $app)) {
            throw "$($app.Name) exited. Check the output above."
        }
    }
}

function Wait-SitHttp {
    param([string]$Url, [string]$Expected = '')

    for ($attempt = 0; $attempt -lt 90; $attempt++) {
        Assert-SitRunning
        $body = & curl.exe --noproxy '*' -fsS --max-time 2 $Url 2>$null
        if ($LASTEXITCODE -eq 0 -and (-not $Expected -or ($body -join '') -match $Expected)) {
            return
        }
        Start-Sleep -Seconds 1
    }
    throw "Service did not become ready at $Url. Check the output above."
}

try {
    foreach ($record in (Read-SitDevApps $paths.AppsFile)) {
        if (Get-SitRecordedProcess $record) {
            throw 'An earlier PowerShell launcher still has active apps. Run .\dev-scripts\stop-dev.ps1 first.'
        }
    }
    if (Test-Path -LiteralPath $paths.StopFile) { Remove-Item -LiteralPath $paths.StopFile }
    $ownsState = $true
    Assert-SitDocker $paths

    $backend = Join-Path $rootDir 'university_backend'
    $frontend = Join-Path $rootDir 'university_frontend'
    $endpointCheck = Join-Path $rootDir 'scripts/check-dev-endpoints.cjs'
    Push-Location -LiteralPath $backend
    try {
        & node $endpointCheck
        if ($LASTEXITCODE -ne 0) { throw 'Check the local backend environment settings before starting.' }
    } finally {
        Pop-Location
    }

    Write-Host 'Starting PostgreSQL...'
    Invoke-SitCompose $paths @('up', '-d', '--wait', '--wait-timeout', '90', 'postgres')
    Assert-SitRunning
    $schemaQuery = 'SELECT to_regclass(''public.'' || quote_ident(''Admin'')) IS NOT NULL;'
    $schema = Invoke-SitCompose $paths @(
        'exec', '-T', 'postgres', 'psql', '-XAt', '-v', 'ON_ERROR_STOP=1',
        '-U', 'sit_local', '-d', 'sit_local', '-c', $schemaQuery
    )
    if ($schema -ne 't') {
        throw "PostgreSQL is running, but the SIT schema is missing. See $($paths.GuidePath) for restore steps."
    }

    Write-Host 'Starting SeaweedFS and Prometheus...'
    Invoke-SitCompose $paths @('up', '-d', '--wait', '--wait-timeout', '90', 'seaweedfs', 'prometheus')
    Wait-SitHttp 'http://127.0.0.1:9333/cluster/status' '"IsLeader"\s*:\s*true'
    Wait-SitHttp 'http://127.0.0.1:8333/'
    Wait-SitHttp 'http://127.0.0.1:8888/'
    Wait-SitHttp 'http://127.0.0.1:9000/-/ready'

    Write-Host 'Frontend URL (starting): http://localhost:3000'
    Write-Host 'Backend URL (starting):  http://localhost:5000/api'
    $previousPort = $env:PORT
    try {
        $env:PORT = '5000'
        $apps += Start-SitApp 'NestJS' $backend 'npm.cmd run start:dev'
    } finally {
        $env:PORT = $previousPort
    }
    ConvertTo-Json -InputObject $apps | Set-Content -LiteralPath $paths.AppsFile
    $apps += Start-SitApp 'Next.js' $frontend 'npm.cmd run dev -- --port 3000'
    ConvertTo-Json -InputObject $apps | Set-Content -LiteralPath $paths.AppsFile

    Wait-SitHttp 'http://127.0.0.1:5000/api/departments'
    Wait-SitHttp 'http://127.0.0.1:3000/api/metrics'
    Write-Host 'Development stack ready.'
    Write-Host 'Frontend: http://localhost:3000'
    Write-Host 'Backend: http://localhost:5000/api'
    Write-Host 'Prometheus: http://127.0.0.1:9000'
    Write-Host 'Ctrl+C stops the apps. Run .\dev-scripts\stop-dev.ps1 to stop the Docker services too.'

    while ($true) {
        Assert-SitRunning
        Start-Sleep -Seconds 1
    }
} catch [System.OperationCanceledException] {
    Write-Host 'Stopping the development apps...'
} finally {
    try {
        if ($ownsState) {
            Stop-SitDevApps $apps
            foreach ($file in @($paths.AppsFile, $paths.StopFile)) {
                if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
            }
        }
    } finally {
        $lock.Dispose()
    }
}
