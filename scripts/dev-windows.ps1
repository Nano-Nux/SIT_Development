# Shared settings and process tracking for the PowerShell development scripts.

function Get-SitDevPaths {
    param([string]$RootDir)

    $postgresEnv = $env:SIT_POSTGRES_ENV_FILE
    if (-not $postgresEnv) {
        $postgresEnv = Join-Path $HOME '.local/share/sit-development/postgres/local.env'
    }
    $stateDir = Join-Path $RootDir 'university_backend/.tmp'
    [pscustomobject]@{
        StateDir = $stateDir
        LockFile = Join-Path $stateDir 'dev-windows.lock'
        AppsFile = Join-Path $stateDir 'dev-windows-apps.json'
        StopFile = Join-Path $stateDir 'dev-windows.stop'
        GuidePath = Join-Path $RootDir 'docs_and_guidelines/guidelines.md'
        PostgresEnv = $postgresEnv
        ComposeArgs = @(
            'compose', '--env-file', $postgresEnv,
            '-f', (Join-Path $RootDir 'postgres-compose.yml'),
            '-f', (Join-Path $RootDir 'compose.dev.yml')
        )
    }
}

function Open-SitDevLock {
    param([string]$Path)

    try {
        return [System.IO.File]::Open($Path, 'OpenOrCreate', 'ReadWrite', 'None')
    } catch [System.IO.IOException] {
        return $null
    }
}

function Assert-SitDocker {
    param($Paths)

    if (-not (Test-Path -LiteralPath $Paths.PostgresEnv -PathType Leaf)) {
        throw "Missing PostgreSQL settings at $($Paths.PostgresEnv). See $($Paths.GuidePath)."
    }
    $dockerHost = $env:DOCKER_HOST
    if (-not $dockerHost) {
        $dockerHost = & docker context inspect --format '{{.Endpoints.docker.Host}}'
        if ($LASTEXITCODE -ne 0) { throw 'Could not inspect the Docker context.' }
    }
    if ($dockerHost -notlike 'npipe:////./pipe/*' -and $dockerHost -notlike 'unix://*') {
        throw 'Select a local Docker context before using the development stack.'
    }
    $dockerOs = & docker info --format '{{.OSType}}'
    if ($LASTEXITCODE -ne 0 -or $dockerOs -ne 'linux') {
        throw 'Start Docker Desktop in Linux container mode and confirm that docker info succeeds.'
    }
}

function Invoke-SitCompose {
    param($Paths, [string[]]$Arguments)

    $composeArgs = $Paths.ComposeArgs
    & docker @composeArgs @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Docker Compose failed: $($Arguments -join ' ')."
    }
}

function Get-SitRecordedProcess {
    param($Record)

    $process = Get-Process -Id $Record.Id -ErrorAction SilentlyContinue
    if (-not $process) { return }
    try {
        $started = [string]$process.StartTime.ToUniversalTime().Ticks
    } catch {
        return
    }
    if ($started -eq $Record.StartTicks) {
        return $process
    }
}

function Read-SitDevApps {
    param([string]$Path)

    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    }
}

function Stop-SitDevApps {
    param([object[]]$Records)

    $failed = @()
    foreach ($record in $Records) {
        $process = Get-SitRecordedProcess $record
        if ($process) {
            & taskkill.exe /PID $process.Id /T /F | Out-Null
            if ($LASTEXITCODE -ne 0 -and (Get-SitRecordedProcess $record)) {
                $failed += $record.Name
            }
        }
    }
    if ($failed.Count -gt 0) {
        throw "Could not stop the tracked apps: $($failed -join ', ')."
    }
}
