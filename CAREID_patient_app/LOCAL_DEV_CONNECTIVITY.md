# CareID Patient App — Local Development Connectivity Guide

## 1. Local Backend & ADB Reverse Setup

When running against the local CareID integration backend (`http://127.0.0.1:3001/api/v1`) on a physical Android device over USB:

1. Verify the local Docker integration backend is healthy:
   ```powershell
   curl.exe -s http://127.0.0.1:3001/api/v1/health
   curl.exe -s http://127.0.0.1:3001/api/v1/ready
   ```
2. Detect your connected Android device:
   ```powershell
   adb devices -l
   ```
3. Configure USB reverse port forwarding so `127.0.0.1:3001` on the phone tunnels to port `3001` on the host machine:
   ```powershell
   adb -s 0025565BN000479 reverse tcp:3001 tcp:3001
   adb -s 0025565BN000479 reverse --list
   ```

## 2. Restoring Connectivity After USB / ADB Restart

If the phone shows `"Unable to reach CareID server"` or `Connection refused` on `127.0.0.1:3001`, check whether the ADB daemon restarted or the USB cable disconnected:

```powershell
adb -s 0025565BN000479 reverse --list
```

If the list is empty, re-apply the reverse tunnel and tap **Retry** in the app:

```powershell
adb -s 0025565BN000479 reverse tcp:3001 tcp:3001
```

## 3. Build & Run Commands

- **Local Debug APK / Run:**
  ```powershell
  cd D:\careid\CAREID_patient_app
  flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:3001/api/v1
  adb -s 0025565BN000479 install -r build\app\outputs\flutter-apk\app-debug.apk
  ```
- **Production Release APK:**
  Release builds (`kReleaseMode`) automatically enforce `https://careapi.vnvision.in/api/v1` and reject localhost/HTTP URLs in `ApiConstants.baseUrl`.
