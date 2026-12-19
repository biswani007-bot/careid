# CareID Patient App — Production ARM64 Release APK Install Final QA Report

**Date:** 2026-12-18  
**Device:** `0025565BN000479` (`product:GalaxianIND model:A001T device:Galaxian`, `arm64-v8a`)  
**Package ID:** `com.example.care_id_doctor_app`  
**Version:** `1.0.0` (`versionCode=1`, `minSdk=24`, `targetSdk=36`)  
**Production API:** `https://careapi.vnvision.in/api/v1`

---

## 1. Pre-Installation Verification

- **ADB Device:** `0025565BN000479` connected and authorized.
- **APK File:** `D:\careid\release_builds\patient_app\CareID_Patient_ARM64_Release.apk`
- **APK SHA-256:** `3276922DEC6F51FC9144C208A8CB6B0E761C0506B3A0441E6F9DA52B201C1B65` (exact match).
- **ABI & Production API Check:** Verified `lib/arm64-v8a/libapp.so` inside the APK contains `https://careapi.vnvision.in/api/v1` (`HAS_PROD_API=True`).
- **Previous Installed Package:** Debug-signed `com.example.care_id_doctor_app` (`signatures=[cdd9f0c5]`).
- **Stale ADB Reverse Cleanup:** Detected `UsbFfs tcp:3001 tcp:3001` and removed it via `adb -s 0025565BN000479 reverse --remove tcp:3001`.

---

## 2. Uninstall & Release APK Installation

- **Uninstall (User-Approved):**
  - `adb -s 0025565BN000479 uninstall com.example.care_id_doctor_app` → **`Success`**
  - Verified `com.careid.doctor` (Doctor App) remained installed and untouched.
- **Install Production Release APK:**
  - `adb -s 0025565BN000479 install "D:\careid\release_builds\patient_app\CareID_Patient_ARM64_Release.apk"` → **`Performing Streamed Install` / `Success`**
- **Installed Package Verification (`dumpsys package com.example.care_id_doctor_app`):**
  - `primaryCpuAbi=arm64-v8a`
  - `versionCode=1 minSdk=24 targetSdk=36`
  - `versionName=1.0.0`
  - `signatures=PackageSignatures{9781f60 version:2, signatures:[aeff44f], past signatures:[]}` (release certificate)

---

## 3. Launch, UI, Production API & Logcat Verification

- **Launch:** `com.example.care_id_doctor_app/.MainActivity` launched cleanly (`mCurrentFocus=Window{db6e58 u0 com.example.care_id_doctor_app/com.example.care_id_doctor_app.MainActivity}`).
- **Observed UI (`uiautomator dump`):**
  - Runtime notification permission dialog appeared on first launch and was granted.
  - Active email OTP verification screen rendered (`Verify Email`, `Enter the 6-digit code sent to b***8@gmail.com.`, `Resend in 00:54`, `Verify & Proceed`, `Secure Vault`), confirming live production API connectivity.
- **Screenshots Captured:**
  - `D:\careid\audit_reports\patient_release_launch.png`
  - `D:\careid\audit_reports\patient_release_splash.png`
- **Logcat Crash Check (`AndroidRuntime:E`, `flutter:I`, `flutter:E`):** **0 fatal exceptions** or startup crashes observed.

---

## 4. Pending Verification

- Full authenticated post-login Patient App verification remains pending manual entry of the 6-digit Email/Mobile OTP by the user.
