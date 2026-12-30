# sniper start | stop | status | logs | update | uninstall
param([string]$Action = "start")
$dir = $PSScriptRoot
$port = (Get-Content (Join-Path $dir ".env") | Where-Object { $_ -like "SNIPER_PORT=*" }) -replace "^SNIPER_PORT=", ""
$url = "http://127.0.0.1:$port/"

# Finds Docker (also right after its installation) and starts it if needed.
function Start-Docker {
  $bin = "$env:ProgramFiles\Docker\Docker"
  if ((Test-Path "$bin\resources\bin") -and $env:Path -notlike "*$bin\resources\bin*") { $env:Path = "$bin\resources\bin;$env:Path" }
  if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { return $false }
  $ErrorActionPreference = "Continue"
  docker info 2>&1 | Out-Null
  if ($LASTEXITCODE -eq 0) { return $true }
  if (-not (Test-Path "$bin\Docker Desktop.exe")) { return $false }
  Write-Host "Starting Docker. The first time takes a few minutes; if its window asks something, answer there."
  Start-Process "$bin\Docker Desktop.exe"
  for ($i = 0; $i -lt 100; $i++) {
    Start-Sleep 3
    docker info 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) { return $true }
  }
  return $false
}

function Dc { & docker compose --project-directory $dir -f (Join-Path $dir "compose.yml") @args; if ($LASTEXITCODE -ne 0) { throw "Docker reported an error (see above). Is Docker Desktop running?" } }

function Wait-Up {
  Write-Host "Starting" -NoNewline
  for ($i = 0; $i -lt 90; $i++) {
    try { Invoke-WebRequest "${url}health" -UseBasicParsing -TimeoutSec 3 | Out-Null; Write-Host ""; Write-Host "Solana Sniper is running: $url"; return } catch { }
    Write-Host "." -NoNewline
    Start-Sleep 1
  }
  Write-Host ""
  Dc logs --tail 20 app
  throw "It did not start. The last messages are above."
}

if ($Action -in "start", "stop", "status", "logs", "update", "uninstall" -and -not (Start-Docker)) { throw "Docker is not running. Start Docker Desktop and try again." }

switch ($Action) {
  "start" { Dc up -d; Wait-Up; if (-not $env:SNIPER_NO_WINDOW) { Start-Process $url } }
  "stop" { Dc stop; Write-Host "Stopped. Your data is kept." }
  "status" { Dc ps }
  "logs" { Dc logs --tail 100 -f app }
  "update" { Dc pull; Dc up -d; Wait-Up }
  "uninstall" {
    if ((Read-Host "Delete Solana Sniper with its paper trades, saved keys and history? Type DELETE") -cne "DELETE") { Write-Host "Nothing was changed."; return }
    Dc down --volumes
    $desktop = [Environment]::GetFolderPath("Desktop")
    if ($desktop) { Remove-Item (Join-Path $desktop "Solana Sniper.lnk") -ErrorAction SilentlyContinue }
    foreach ($f in "compose.yml", ".env", "sniper.ps1", "sniper.cmd") { Remove-Item (Join-Path $dir $f) -Force -ErrorAction SilentlyContinue }
    Write-Host "Removed."
  }
  default { Write-Host "usage: sniper start | stop | status | logs | update | uninstall" }
}
