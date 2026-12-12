<#
.SYNOPSIS
    ZMonitor installer for Windows Server.

.DESCRIPTION
    Requires Docker to already be running (Docker Desktop with the WSL2
    backend, or Docker Engine). Windows Server needs WSL2 and/or Hyper-V
    enabled first, which usually requires a reboot, so this script does not
    attempt to silently install Docker itself - it checks for it and gives
    you the official install steps if it's missing.

    Once Docker is present, this pulls the published ZMonitor image and
    starts it - the same outcome as install-zmonitor.sh on Linux.

.PARAMETER Version
    Image tag to pull. Default: latest

.PARAMETER Port
    Host port to expose. Default: 3001

.PARAMETER InstallDir
    Where the compose file and data are stored. Default: C:\zmonitor

.EXAMPLE
    .\install-zmonitor.ps1

.EXAMPLE
    .\install-zmonitor.ps1 -Port 8080 -InstallDir "D:\zmonitor"
#>

param(
    [string]$Version = "latest",
    [int]$Port = 3001,
    [string]$InstallDir = "C:\zmonitor"
)

$ErrorActionPreference = "Stop"

$Image = "ghcr.io/vivekjaiswar/zmonitor:$Version"
$DataDir = Join-Path $InstallDir "data"
$ComposeFile = Join-Path $InstallDir "compose.yaml"

function Log($msg) {
    Write-Host ""
    Write-Host "==> $msg" -ForegroundColor Cyan
}

Log "Checking for Docker..."
$dockerCmd = Get-Command docker -ErrorAction SilentlyContinue
$dockerWorks = $false
if ($dockerCmd) {
    try {
        docker info *> $null
        $dockerWorks = $true
    } catch {
        $dockerWorks = $false
    }
}

if (-not $dockerWorks) {
    Write-Host ""
    Write-Host "Docker isn't installed or isn't running." -ForegroundColor Yellow
    Write-Host "Windows Server needs WSL2 and/or Hyper-V enabled before Docker can run,"
    Write-Host "which usually requires a reboot - so this script won't attempt to do it"
    Write-Host "silently. Please:"
    Write-Host ""
    Write-Host "  1. Install Docker: https://docs.docker.com/desktop/setup/install/windows-install/"
    Write-Host "     (or Docker Engine directly, for a headless Windows Server setup:"
    Write-Host "     https://docs.docker.com/engine/install/)"
    Write-Host "  2. Make sure 'docker info' runs without error"
    Write-Host "  3. Re-run this script"
    Write-Host ""
    exit 1
}

Write-Host "Docker is installed and running: $(docker --version)"

$portInUse = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
$portIsOurs = docker ps --filter "name=^zmonitor$" --format "{{.Ports}}" 2>$null | Select-String -SimpleMatch ":$Port->"
if ($portInUse -and -not $portIsOurs) {
    Write-Host "ERROR: port $Port is already in use. Re-run with a free port, e.g. .\install-zmonitor.ps1 -Port 3011" -ForegroundColor Red
    exit 1
}

Log "Setting up $InstallDir ..."
New-Item -ItemType Directory -Force -Path $DataDir | Out-Null

Log "Writing compose file to $ComposeFile ..."
$composeContent = @"
services:
  zmonitor:
    image: $Image
    container_name: zmonitor
    restart: unless-stopped
    ports:
      - "${Port}:3001"
    volumes:
      - ${DataDir}:/app/data
"@
Set-Content -Path $ComposeFile -Value $composeContent -Encoding UTF8

Log "Pulling ZMonitor image ($Image)..."
docker compose -f $ComposeFile pull

Log "Starting ZMonitor..."
docker compose -f $ComposeFile up -d

Log "Installing daily auto-update (turn off: Disable-ScheduledTask -TaskName 'ZMonitor Update')..."
# Same steps as zmonitor-update on Linux: back up data, switch image, roll back if not healthy in 10 minutes.
$updateScript = Join-Path $InstallDir "zmonitor-update.ps1"
$updateContent = @'
$Dir = "__INSTALL_DIR__"
$Compose = Join-Path $Dir "compose.yaml"
$Data = Join-Path $Dir "data"
$Backup = Join-Path $Dir "data.pre-update"
$BadFile = Join-Path $Dir ".bad-image"
$Image = (Select-String -Path $Compose -Pattern '^\s*image:\s*(\S+)').Matches[0].Groups[1].Value

$old = docker inspect -f '{{.Image}}' zmonitor
if ($LASTEXITCODE -ne 0) { Write-Output "ZMonitor container not found."; exit 1 }
docker compose -f $Compose pull -q
if ($LASTEXITCODE -ne 0) { Write-Output "Pull failed; keeping the current version."; exit 1 }
$new = docker image inspect -f '{{.Id}}' $Image
if ($new -eq $old) { Write-Output "Already up to date."; exit 0 }
if ((Test-Path $BadFile) -and ((Get-Content $BadFile) -eq $new)) {
    docker tag $old $Image
    Write-Output "Skipping $new : it failed its health check before."; exit 0
}

Write-Output "Updating to $new ..."
docker compose -f $Compose stop
if (Test-Path $Backup) { Remove-Item -Recurse -Force $Backup }
Copy-Item -Recurse $Data $Backup
docker compose -f $Compose up -d

for ($i = 0; $i -lt 60; $i++) {
    $status = docker inspect -f '{{.State.Health.Status}}' zmonitor
    if ($status -eq "healthy") { Write-Output "Updated."; exit 0 }
    if ($status -eq "unhealthy") { break }
    Start-Sleep -Seconds 10
}

Write-Output "New image did not become healthy; rolling back."
Set-Content -Path $BadFile -Value $new
docker compose -f $Compose stop
Remove-Item -Recurse -Force $Data
Move-Item $Backup $Data
docker tag $old $Image
docker compose -f $Compose up -d
exit 1
'@
Set-Content -Path $updateScript -Value $updateContent.Replace("__INSTALL_DIR__", $InstallDir) -Encoding UTF8

# Register only on first install, so a customer who disabled the task stays opted out after re-running this script.
if (-not (Get-ScheduledTask -TaskName "ZMonitor Update" -ErrorAction SilentlyContinue)) {
    $action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$updateScript`""
    $trigger = New-ScheduledTaskTrigger -Daily -At 3am -RandomDelay (New-TimeSpan -Hours 1)
    Register-ScheduledTask -TaskName "ZMonitor Update" -Action $action -Trigger $trigger -User "SYSTEM" -RunLevel Highest | Out-Null
}

Log "Waiting for ZMonitor to become healthy..."
$healthy = $false
for ($i = 0; $i -lt 30; $i++) {
    $status = (docker inspect --format='{{.State.Health.Status}}' zmonitor 2>$null)
    if ($status -eq "healthy") {
        $healthy = $true
        break
    }
    Start-Sleep -Seconds 2
}
if (-not $healthy) {
    Write-Host "Container did not report healthy yet - check 'docker logs zmonitor'." -ForegroundColor Yellow
}

$publicIp = $null
try {
    $publicIp = (Invoke-RestMethod -Uri "https://ifconfig.me/ip" -TimeoutSec 5)
} catch {
    $publicIp = $null
}
if (-not $publicIp) {
    $publicIp = "<this-server-ip>"
}

Write-Host ""
Write-Host "================================================="
Write-Host " ZMonitor is live!"
Write-Host " URL:  http://${publicIp}:${Port}"
Write-Host " Data: $DataDir"
Write-Host "================================================="
