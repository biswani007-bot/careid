# CareID Doctor App — Local Integration Dev Helper
# Delegates to the unified durable local Android dev script.
param(
  [string]$DeviceSerial = "",
  [switch]$Watch
)

& "D:\careid\start_local_android_dev.ps1" -DeviceSerial $DeviceSerial -App Doctor -Watch:$Watch
