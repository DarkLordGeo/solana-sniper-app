# Solana Sniper installer for Windows (paper trading only). Installs Docker Desktop too
# if it is missing, and asks before every step that needs administrator rights:
#   irm https://raw.githubusercontent.com/DarkLordGeo/solana-sniper-app/main/install.ps1 | iex
# Running it again keeps the data and settings. $env:SNIPER_PORT = 8790 picks another port.
# Plain ASCII and no "exit": it also runs in Windows PowerShell 5.1.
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

function Confirm-Step([string]$Question) { (Read-Host "$Question [y/N]") -match "^(y|yes)$" }

# True when Docker can be used now; false when stopped, refused or a restart is due.
function Install-Docker([string]$Base) {
  $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
  if (-not $cpu.VirtualizationFirmwareEnabled -and -not (Get-CimInstance Win32_ComputerSystem).HypervisorPresent) {
    Write-Host "Virtualization is switched off on this PC, and Docker needs it. Switch it on in the BIOS/UEFI settings (Intel VT-x or AMD-V), then run this again." -ForegroundColor Yellow
    return $false
  }
  Write-Host "Solana Sniper runs inside Docker Desktop, which is not on this PC. This will:"
  Write-Host "  - switch on the Windows Subsystem for Linux (WSL), if it is off"
  Write-Host "  - download Docker Desktop from docker.com (over 500 MB) and install it"
  Write-Host "Windows will ask for administrator permission, and a restart may be needed."
  Write-Host "Docker Desktop has its own terms (free for personal use): https://www.docker.com/legal/docker-subscription-service-agreement/"
  if (-not (Confirm-Step "Accept Docker's terms and install it now?")) { Write-Host "Nothing was installed."; return $false }

  $ErrorActionPreference = "Continue"
  wsl.exe --status 2>&1 | Out-Null; $hasWsl = $LASTEXITCODE -eq 0
  $ErrorActionPreference = "Stop"
  if (-not $hasWsl) {
    Write-Host "Switching on WSL..."
    $p = Start-Process wsl.exe -ArgumentList "--install", "--no-distribution" -Verb RunAs -Wait -PassThru
    if ($p.ExitCode -notin 0, 3010) { throw "WSL could not be switched on (code $($p.ExitCode)). Run Windows Update, then try again." }
  }

  $arch = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "amd64" }
  $exe = Join-Path ([IO.Path]::GetTempPath()) "DockerDesktopInstaller.exe"
  Write-Host "Downloading Docker Desktop..."
  $ProgressPreference = "SilentlyContinue"   # the progress bar makes Windows PowerShell many times slower
  Invoke-WebRequest "https://desktop.docker.com/win/main/$arch/Docker%20Desktop%20Installer.exe" -OutFile $exe -UseBasicParsing
  $sig = Get-AuthenticodeSignature $exe
  if ($sig.Status -ne "Valid" -or $sig.SignerCertificate.Subject -notmatch "Docker Inc") { Remove-Item $exe -Force; throw "The downloaded installer is not signed by Docker. It was deleted and not run." }
  Write-Host "Installing Docker Desktop. This takes a few minutes..."
  $p = Start-Process $exe -ArgumentList "install", "--quiet", "--accept-license", "--backend=wsl-2" -Verb RunAs -Wait -PassThru
  Remove-Item $exe -Force -ErrorAction SilentlyContinue
  if ($p.ExitCode -notin 0, 3010) { throw "Docker Desktop could not be installed (code $($p.ExitCode))." }

  if (-not $hasWsl -or $p.ExitCode -eq 3010) {
    if (Confirm-Step "Windows has to restart. The installation then continues by itself after you sign in. Save your work first. Restart now?") {
      # Runs once, at the next sign-in of this user.
      Set-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce" "SolanaSniperInstall" "powershell -NoProfile -NoExit -ExecutionPolicy Bypass -Command `"irm $Base/install.ps1 | iex`""
      Restart-Computer
    } else { Write-Host "Restart when it suits you, then run the same line again." }
    return $false
  }
  return $true
}

function Install-SolanaSniper {
  $ErrorActionPreference = "Stop"
  $base = "https://raw.githubusercontent.com/DarkLordGeo/solana-sniper-app/main"
  $image = "ghcr.io/darklordgeo/solana-sniper-app:latest"
  $dir = if ($env:SNIPER_DIR) { $env:SNIPER_DIR } else { Join-Path $env:LOCALAPPDATA "SolanaSniper" }
  $port = if ($env:SNIPER_PORT) { $env:SNIPER_PORT } else { "8788" }
  $settings = Join-Path $dir ".env"
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

  $known = (Get-Command docker -ErrorAction SilentlyContinue) -or (Test-Path "$env:ProgramFiles\Docker\Docker\Docker Desktop.exe")
  if (-not $known -and -not (Install-Docker $base)) { return }
  if (-not (Start-Docker)) { Write-Host "Docker did not start. Open Docker Desktop, wait until it is ready, then run the same line again." -ForegroundColor Yellow; return }
  # Messages on the error stream must not stop the script here.
  $ErrorActionPreference = "Continue"
  docker volume inspect solana-sniper-app_db 2>&1 | Out-Null; $hasData = $LASTEXITCODE -eq 0
  $ErrorActionPreference = "Stop"

  if (-not (Test-Path $settings)) {
    # The database remembers its first password: a new one would lock the data.
    if ($hasData) { Write-Host "Data of an earlier install exists, but its settings file $settings is missing. Nothing was changed." -ForegroundColor Yellow; return }
    $probe = New-Object Net.Sockets.TcpClient
    try { $probe.Connect("127.0.0.1", [int]$port); $used = $true } catch { $used = $false } finally { $probe.Close() }
    if ($used) { Write-Host "Port $port is in use. Run `$env:SNIPER_PORT = 8790 and then this again." -ForegroundColor Yellow; return }
  }

  New-Item -ItemType Directory -Force $dir | Out-Null
  foreach ($f in "compose.yml", "sniper.ps1") {
    Invoke-WebRequest "$base/$f" -OutFile (Join-Path $dir "$f.new") -UseBasicParsing
    Move-Item (Join-Path $dir "$f.new") (Join-Path $dir $f) -Force
  }
  # Works where running .ps1 files is switched off.
  Set-Content (Join-Path $dir "sniper.cmd") '@powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0sniper.ps1" %*', '@if errorlevel 1 pause' -Encoding Ascii
  if (-not (Test-Path $settings)) {
    $bytes = New-Object byte[] 24
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create(); $rng.GetBytes($bytes); $rng.Dispose()
    $password = -join ($bytes | ForEach-Object { $_.ToString("x2") })
    Set-Content $settings "SNIPER_IMAGE=$image", "SNIPER_PORT=$port", "DB_PASSWORD=$password" -Encoding Ascii
  }

  $desktop = [Environment]::GetFolderPath("Desktop")
  if ($env:OS -eq "Windows_NT" -and $desktop) {
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $desktop "Solana Sniper.lnk"))
    $link.TargetPath = Join-Path $dir "sniper.cmd"
    $link.Arguments = "start"
    $link.Save()
  }
  $shell = (Get-Process -Id $PID).Path
  & $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir "sniper.ps1") start
  if ($LASTEXITCODE -ne 0) { return }
  Write-Host "Next time: the Solana Sniper icon on the desktop, or $dir\sniper.cmd start | stop | update | uninstall"
  Write-Host "If live prices do not arrive, add your own Solana service under Settings."
}
Install-SolanaSniper
