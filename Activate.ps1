# Cloud Application - isolated local Docker Compose launcher (PowerShell 5.1+).
[CmdletBinding()]
param(
    [ValidatePattern('^[a-z0-9][a-z0-9_-]*$')]
    [string]$ProjectName = 'cloudapp-local',
    [ValidateRange(0,65535)]
    [int]$Port = 0,
    [switch]$SkipBuild,
    [switch]$NoBrowser,
    [switch]$Stop,
    [switch]$CreateAdmin
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$originalLocation = Get-Location
$keys = @('CLOUD_APP_IMAGE','CLOUD_ENV_FILE','CLOUD_SECRETS_DIR','APP_PUBLISH_IP','APP_PUBLISH_PORT')
$saved = @{}
foreach ($key in $keys) { $saved[$key] = [Environment]::GetEnvironmentVariable($key, 'Process') }
$docker = $null

function Find-Docker {
    $cmd = Get-Command docker.exe -ErrorAction SilentlyContinue
    if (-not $cmd) { $cmd = Get-Command docker -ErrorAction SilentlyContinue }
    if ($cmd) { return $cmd.Source }
    $candidates = @()
    if ($env:ProgramFiles) { $candidates += (Join-Path $env:ProgramFiles 'Docker\Docker\resources\bin\docker.exe') }
    if ($env:LOCALAPPDATA) { $candidates += (Join-Path $env:LOCALAPPDATA 'Programs\DockerDesktop\resources\bin\docker.exe') }
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
    throw 'Docker CLI not found. Start/install Docker Desktop, or use ./start.sh inside WSL with Docker available.'
}

function Test-DockerCommand {
    param([string[]]$Arguments)
    $oldPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        & $script:docker @Arguments 2>$null | Out-Null
        return ($LASTEXITCODE -eq 0)
    }
    finally { $ErrorActionPreference = $oldPreference }
}

function Invoke-Docker {
    param([string[]]$Arguments)
    & $script:docker @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Docker command failed (exit $LASTEXITCODE)." }
}

function Ensure-Engine {
    if (Test-DockerCommand @('info','--format','{{.ServerVersion}}')) { return }
    $candidates = @()
    if ($env:ProgramFiles) { $candidates += (Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe') }
    if ($env:LOCALAPPDATA) { $candidates += (Join-Path $env:LOCALAPPDATA 'Programs\DockerDesktop\Docker Desktop.exe') }
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            Write-Host 'Starting Docker Desktop...'
            Start-Process -FilePath $candidate
            break
        }
    }
    Write-Host 'Waiting for the Docker engine (up to 120 seconds)...'
    $deadline = [DateTime]::UtcNow.AddSeconds(120)
    while ([DateTime]::UtcNow -lt $deadline) {
        Start-Sleep -Seconds 3
        if (Test-DockerCommand @('info','--format','{{.ServerVersion}}')) { return }
    }
    throw 'Docker engine is unavailable. Open Docker Desktop and wait until it is running.'
}

function New-SecretFile {
    param([string]$Path)
    # CreateNew never overwrites an existing password.
    $bytes = New-Object byte[] 32
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    $value = [BitConverter]::ToString($bytes).Replace('-','').ToLowerInvariant()
    $data = [System.Text.Encoding]::ASCII.GetBytes($value)
    $stream = [System.IO.File]::Open($Path,[System.IO.FileMode]::CreateNew,[System.IO.FileAccess]::Write,[System.IO.FileShare]::None)
    try { $stream.Write($data,0,$data.Length) } finally { $stream.Dispose() }
}

try {
    Set-Location -LiteralPath $root
    if (-not (Test-Path -LiteralPath 'compose.yaml') -or -not (Test-Path -LiteralPath '.env.example')) {
        throw 'Project files are missing. Extract the complete ZIP before starting.'
    }
    $docker = Find-Docker
    Ensure-Engine
    $endpoint = $env:DOCKER_HOST
    if ($env:DOCKER_CONTEXT -or -not $endpoint) {
        $endpoint = (& $docker context inspect --format '{{.Endpoints.docker.Host}}' | Out-String).Trim()
        if ($LASTEXITCODE -ne 0) { throw 'Could not determine the Docker context.' }
    }
    if ($endpoint -notmatch '^(unix://|npipe:////\./pipe/)') { throw 'Refusing non-local Docker endpoint. Switch to your local Docker context.' }
    $osType = (& $docker info --format '{{.OSType}}' | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $osType -ne 'linux') { throw 'Switch Docker to Linux containers.' }
    Invoke-Docker @('compose','version')

    # Use a private local directory and separate Compose project; do not touch
    # .env or secrets/ used by earlier laboratory installations.
    $localRel = ".local-run/$ProjectName"
    $local = Join-Path $root $localRel
    $envFile = Join-Path $local '.env'
    $secretDir = Join-Path $local 'secrets'
    $portFile = Join-Path $local 'port.txt'
    $dbSecret = Join-Path $secretDir 'lab_db_password'
    $authSecret = Join-Path $secretDir 'auth_secret'
    if ($Port -eq 0) {
        $Port = 8080
        if (Test-Path -LiteralPath $portFile -PathType Leaf) {
            $storedPort = 0
            if ([int]::TryParse((Get-Content -LiteralPath $portFile -Raw).Trim(), [ref]$storedPort) -and $storedPort -ge 1 -and $storedPort -le 65535) {
                $Port = $storedPort
            } else { throw 'Invalid local port.txt. Supply -Port 8080 or another free port.' }
        }
    }
    $env:CLOUD_APP_IMAGE = "cloud-application:local-$ProjectName"
    $env:CLOUD_ENV_FILE = "$localRel/.env"
    $env:CLOUD_SECRETS_DIR = "$localRel/secrets"
    $env:APP_PUBLISH_IP = '127.0.0.1'
    $env:APP_PUBLISH_PORT = [string]$Port
    $compose = @('compose','-p',$ProjectName,'--env-file',$envFile,'-f','compose.yaml')

    if ($Stop) {
        if (-not (Test-Path -LiteralPath $envFile -PathType Leaf)) { throw 'This local project has not been initialized in this folder.' }
        Invoke-Docker ($compose + @('stop'))
        Write-Host 'Stopped. Database and object volumes are preserved.'
        return
    }

    $hasVolume = Test-DockerCommand @('volume','inspect',"${ProjectName}_postgres_data")
    if ($hasVolume -and ((-not (Test-Path -LiteralPath $dbSecret -PathType Leaf)) -or (-not (Test-Path -LiteralPath $authSecret -PathType Leaf)))) {
        throw 'Existing database volume but missing local secrets. Use the original project folder, or choose a different -ProjectName. No data was modified.'
    }
    New-Item -ItemType Directory -Force -Path $secretDir | Out-Null
    if (-not (Test-Path -LiteralPath $envFile -PathType Leaf)) {
        Copy-Item -LiteralPath '.env.example' -Destination $envFile
    }
    foreach ($file in @($dbSecret,$authSecret)) {
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { New-SecretFile $file }
        if ((Get-Item -LiteralPath $file).Length -eq 0) { throw "Empty secret file: $file. Restore the original secret; it will not be overwritten." }
    }

    Write-Host '[1/4] Checking Compose configuration...'
    Invoke-Docker ($compose + @('config','--quiet'))

    Write-Host '[2/4] Preparing images (first run needs internet)...'
    if (-not $SkipBuild -or -not (Test-DockerCommand @('image','inspect',$env:CLOUD_APP_IMAGE))) {
        Invoke-Docker @('build','-t',$env:CLOUD_APP_IMAGE,'.')
    } else { Write-Host 'Using the existing local application image.' }
    if (-not (Test-DockerCommand @('image','inspect','postgres:18'))) {
        Invoke-Docker @('pull','postgres:18')
    }

    Write-Host '[3/4] Starting PostgreSQL, migrations, app and notification...'
    try {
        Invoke-Docker ($compose + @('up','-d','--no-build','--pull','never'))
    } catch {
        & $docker @compose ps -a
        Write-Host "Check whether port $Port is free. You can retry with -Port 8085."
        throw
    }
    [System.IO.File]::WriteAllText($portFile,[string]$Port,[System.Text.Encoding]::ASCII)

    Write-Host '[4/4] Waiting for HTTP and database readiness...'
    $base = "http://127.0.0.1:$Port"
    $deadline = [DateTime]::UtcNow.AddSeconds(120)
    $ready = $false
    while ([DateTime]::UtcNow -lt $deadline) {
        try {
            $status = Invoke-RestMethod -Uri "$base/status" -TimeoutSec 3
            # /service-count uses the real database, unlike /status.
            $count = Invoke-RestMethod -Uri "$base/service-count" -TimeoutSec 3
            if ($status.status -eq 'ok' -and $null -ne $count.services) {
                $ready = $true
                break
            }
        } catch { Start-Sleep -Seconds 2 }
        if (-not $ready) { Start-Sleep -Seconds 1 }
    }
    Invoke-Docker ($compose + @('ps','-a'))
    if (-not $ready) {
        throw "Readiness check failed. Run: docker logs --tail 50 ${ProjectName}-app-1 ; docker logs --tail 50 ${ProjectName}-migrate-1"
    }
    Write-Host ''
    Write-Host "Cloud Application is ready: $base/docs" -ForegroundColor Green
    Write-Host "Status: $base/status | Database service count: $($count.services)"
    if ($CreateAdmin) {
        Invoke-Docker ($compose + @('exec','app','python','-m','app.local_admin'))
    }
    if (-not $NoBrowser) { Start-Process "$base/docs" }
}
catch {
    Write-Host ("ERROR: " + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
finally {
    foreach ($key in $keys) { [Environment]::SetEnvironmentVariable($key,$saved[$key],'Process') }
    Set-Location $originalLocation
}
