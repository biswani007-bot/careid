<#
.SYNOPSIS
  Durable local-development connectivity & launcher for CareID Patient App and Doctor App
  on a physical Android device over USB ADB reverse (http://127.0.0.1:3001/api/v1).
.DESCRIPTION
  1. Verifies Docker integration backend health (/api/v1/health) and readiness (/api/v1/ready).
  2. Dynamically detects the connected, authorized Android device (or uses -DeviceSerial).
  3. Establishes `adb reverse tcp:3001 tcp:3001` and verifies device-side curl reachability.
  4. Launches Patient App, Doctor App, or Both.
  5. Optional -Watch mode monitors the ADB reverse tunnel and automatically restores it if
     ADB restarts or the USB device reconnects during local development.
#>
param(
  [string]$DeviceSerial = "",
  [ValidateSet("Both", "Patient", "Doctor", "TunnelOnly")]
  [string]$App = "Both",
  [switch]$Watch,
  [int]$WatchIntervalSeconds = 5
)

$ErrorActionPreference = "Stop"

function Test-BackendReady {
  try {
    $health = Invoke-RestMethod -Uri "http://127.0.0.1:3001/api/v1/health" -TimeoutSec 5
    $ready = Invoke-RestMethod -Uri "http://127.0.0.1:3001/api/v1/ready" -TimeoutSec 5
    return ($health.data.status -eq "ok" -and $ready.data.status -eq "ready" -and $ready.data.database -eq "connected")
  } catch {
    return $false
  }
}

function Resolve-AuthorizedDevice([string]$PreferredSerial) {
  $raw = adb devices -l
  $authorized = @()
  foreach ($line in $raw) {
    if ($line -match "^([^\s]+)\s+device(\s|$)") {
      $authorized += $Matches[1]
    }
  }
  if ($authorized.Count -eq 0) {
    $unauth = $raw | Select-String "unauthorized"
    if ($unauth) {
      throw "Android device detected but unauthorized. Accept the USB debugging prompt on the device."
    }
    throw "No authorized Android device connected. Connect device via USB with USB debugging enabled."
  }
  if (-not [string]::IsNullOrWhiteSpace($PreferredSerial)) {
    if ($authorized -contains $PreferredSerial) {
      return $PreferredSerial
    }
    throw "Requested device '$PreferredSerial' not found among authorized devices: $($authorized -join ', ')"
  }
  return $authorized[0]
}

function Ensure-AdbReverse([string]$Serial) {
  $list = adb -s $Serial reverse --list 2>$null
  if (-not ($list -match "tcp:3001\s+tcp:3001")) {
    adb -s $Serial reverse tcp:3001 tcp:3001 | Out-Null
    $list = adb -s $Serial reverse --list 2>$null
    if (-not ($list -match "tcp:3001\s+tcp:3001")) {
      throw "Failed to establish adb reverse tcp:3001 tcp:3001 on $Serial."
    }
    return $true
  }
  return $false
}

Write-Host "1. Checking local integration backend (http://127.0.0.1:3001/api/v1)..." -ForegroundColor Cyan
if (-not (Test-BackendReady)) {
  Write-Host "   Backend not ready. Starting careid-local-integration..." -ForegroundColor Yellow
  docker compose -f "D:\careid\docker-compose.integration.yml" up -d
  Start-Sleep -Seconds 5
  if (-not (Test-BackendReady)) {
    throw "Backend on http://127.0.0.1:3001/api/v1 is still not ready. Check Docker Desktop and container logs."
  }
}
Write-Host "   Backend is healthy and PostgreSQL is connected." -ForegroundColor Green

Write-Host "2. Detecting connected Android device..." -ForegroundColor Cyan
$serial = Resolve-AuthorizedDevice -PreferredSerial $DeviceSerial
Write-Host "   Using device: $serial" -ForegroundColor Green

Write-Host "3. Ensuring ADB reverse tunnel (tcp:3001 -> tcp:3001)..." -ForegroundColor Cyan
Ensure-AdbReverse -Serial $serial | Out-Null
adb -s $serial reverse --list

$hasCurl = adb -s $serial shell "command -v curl >/dev/null 2>&1 && echo YES" 2>$null
if ($hasCurl -match "YES") {
  $deviceHealth = adb -s $serial shell "curl -s --connect-timeout 4 -w ' HTTP:%{http_code}' http://127.0.0.1:3001/api/v1/health" 2>$null
  if (-not ($deviceHealth -match "HTTP:200")) {
    throw "Device-side health check failed ($deviceHealth). Ensure USB connection and ADB reverse are active."
  }
  Write-Host "   Device-side health check passed ($deviceHealth)." -ForegroundColor Green
} else {
  Write-Host "   ADB reverse tunnel tcp:3001 -> tcp:3001 verified active (host /health & /ready passed)." -ForegroundColor Green
}

if ($App -eq "Patient" -or $App -eq "Both") {
  Write-Host "4. Launching CareID Patient App..." -ForegroundColor Cyan
  adb -s $serial shell monkey -p com.example.care_id_doctor_app -c android.intent.category.LAUNCHER 1 | Out-Null
}
if ($App -eq "Doctor" -or $App -eq "Both") {
  Write-Host "4. Launching CareID Doctor App..." -ForegroundColor Cyan
  adb -s $serial shell monkey -p com.careid.doctor -c android.intent.category.LAUNCHER 1 | Out-Null
}

if ($Watch) {
  Write-Host "`n[Watch Mode] Monitoring ADB reverse tcp:3001 every ${WatchIntervalSeconds}s (Ctrl+C to stop)..." -ForegroundColor Cyan
  while ($true) {
    Start-Sleep -Seconds $WatchIntervalSeconds
    try {
      $currentSerial = Resolve-AuthorizedDevice -PreferredSerial $DeviceSerial
      $restored = Ensure-AdbReverse -Serial $currentSerial
      if ($restored) {
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Restored adb reverse tcp:3001 on $currentSerial" -ForegroundColor Yellow
      }
    } catch {
      Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Waiting for device/ADB: $($_.Exception.Message)" -ForegroundColor DarkYellow
    }
  }
}
