<#
.SYNOPSIS
  Safe local development launcher for CareID Patient Flutter App on physical Android.
  Supports USB ADB reverse (default, http://127.0.0.1:3001/api/v1) and optional LAN
  verification (-Transport LAN), checks Backend health from both host and device,
  optionally builds/installs the debug APK (-BuildAndInstall), and launches
  com.example.care_id_doctor_app.
#>
param(
  [string]$DeviceSerial = "",
  [ValidateSet("ADB", "LAN")]
  [string]$Transport = "ADB",
  [switch]$BuildAndInstall,
  [switch]$DevAutoAuth
)

$ErrorActionPreference = "Stop"

Write-Host "Checking integration Backend health on http://localhost:3001/api/v1/health..."
try {
  $hostHealth = Invoke-RestMethod -Uri "http://localhost:3001/api/v1/health" -TimeoutSec 5
  if ($hostHealth.data.status -ne "ok") {
    Write-Error "Integration Backend returned unexpected health status."
    exit 1
  }
} catch {
  Write-Error "Integration Backend on http://localhost:3001/api/v1 is not reachable. Ensure careid-integration-backend is running."
  exit 1
}

$rawDevices = adb devices -l
$unauthorized = $rawDevices | Select-String "unauthorized"
if ($unauthorized -and -not ($rawDevices | Select-String "device\s+")) {
  Write-Error "Android device is connected but unauthorized. Accept the USB debugging prompt on the Redmi 8A."
  exit 1
}

$devicesOutput = $rawDevices | Select-String "device\s+"
if (-not $devicesOutput) {
  Write-Error "No authorized Android device found. Connect Redmi 8A via USB and enable USB debugging."
  exit 1
}

if ([string]::IsNullOrWhiteSpace($DeviceSerial)) {
  $DeviceSerial = ($devicesOutput[0].ToString().Trim() -split "\s+")[0]
}
Write-Host "Using Android device: $DeviceSerial"

$apiBaseUrl = "http://127.0.0.1:3001/api/v1"

if ($Transport -eq "LAN") {
  $lanIp = (Get-NetIPAddress -AddressFamily IPv4 |
    Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' -and $_.InterfaceAlias -notmatch 'vEthernet|WSL|Docker|Loopback' } |
    Select-Object -First 1).IPAddress
  if ([string]::IsNullOrWhiteSpace($lanIp)) {
    Write-Error "No active LAN IPv4 address found on Windows host. Use -Transport ADB instead."
    exit 1
  }
  $apiBaseUrl = "http://${lanIp}:3001/api/v1"
  Write-Host "Testing LAN reachability from Android device to $apiBaseUrl/health..."
} else {
  Write-Host "Refreshing adb reverse tcp:3001 tcp:3001..."
  try { adb -s $DeviceSerial reverse --remove tcp:3001 2>$null | Out-Null } catch {}
  adb -s $DeviceSerial reverse tcp:3001 tcp:3001 | Out-Null
  Write-Host "Active reverse tunnels:"
  adb -s $DeviceSerial reverse --list

  # Guard against MIUI / Android USB power-saving clearing reverse sockets
  $activeList = adb -s $DeviceSerial reverse --list
  if (-not ($activeList -match "tcp:3001")) {
    Write-Host "Re-applying adb reverse tcp:3001 tcp:3001..."
    adb -s $DeviceSerial reverse tcp:3001 tcp:3001 | Out-Null
  }
}

Write-Host "Checking integration Backend health from Android device ($apiBaseUrl/health)..."
$health = adb -s $DeviceSerial shell "/system/bin/curl -s --connect-timeout 4 -w ' HTTP:%{http_code}' $apiBaseUrl/health"
Write-Host "Device health check: $health"
if (-not ($health -match "HTTP:200")) {
  if ($Transport -eq "LAN") {
    Write-Error "LAN health check failed ($health). Windows Firewall or Public Wi-Fi profile may block port 3001. Run without -Transport LAN to use USB ADB reverse."
  } else {
    Write-Error "Integration Backend on 127.0.0.1:3001 is unreachable from device."
  }
  exit 1
}

if ($BuildAndInstall) {
  Write-Host "Building debug APK with API_BASE_URL=$apiBaseUrl..."
  $defines = @("--dart-define=API_BASE_URL=$apiBaseUrl")
  if ($DevAutoAuth) {
    $defines += "--dart-define=DEV_AUTO_AUTH=true"
  }
  flutter build apk --debug @defines
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  adb -s $DeviceSerial install -r build\app\outputs\flutter-apk\app-debug.apk
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

Write-Host "Launching CareID Patient App (com.example.care_id_doctor_app)..."
adb -s $DeviceSerial shell am start -n com.example.care_id_doctor_app/.MainActivity
