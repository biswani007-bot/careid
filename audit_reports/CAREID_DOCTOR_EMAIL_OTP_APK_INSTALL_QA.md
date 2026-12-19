# CareID — Doctor App Release APK Installation QA Report

**Date:** 2026-12-17  
**Connected Device:** `0025565BN000479` (`A001T`, authorized)  
**Package ID:** `com.careid.doctor`  
**Production API:** `https://careapi.vnvision.in/api/v1`

---

## 1. APK Verification

- **APK Path:** `D:\careid\CAREID_doctor_app\build\app\outputs\flutter-apk\app-release.apk`
- **Size / Timestamp:** `106,752,116` bytes (`2026-12-17 23:12:00`) — built after commit `22e9849` (Doctor Email OTP implementation).
- **Signing Certificate (`apksigner verify --print-certs`):**
  - Signer DN: `CN=CareID Doctor, OU=Mobile, O=CareID, L=Bengaluru, ST=KA, C=IN`
  - SHA-256: `e70d81149dd8dd0a18febb381a3f0624135c7152f77d47773a89ce1d5d130dc2`

---

## 2. Installation Result — BLOCKED BY SIGNING CONFLICT

- **Command:** `adb -s 0025565BN000479 install -r "D:\careid\CAREID_doctor_app\build\app\outputs\flutter-apk\app-release.apk"`
- **Result:** `Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE: Existing package com.careid.doctor signatures do not match newer version; ignoring!]`
- **Cause:** The currently installed `com.careid.doctor` on `0025565BN000479` is signed with the debug keystore (`CN=Android Debug`, `signatures:[cdd9f0c5]`), whereas `app-release.apk` is signed with the release keystore (`CN=CareID Doctor`).
- Per instructions (*"If signatures do not match, stop and report the conflict. Do not uninstall the existing application or clear its data without explicit approval."*), the existing app was **not** uninstalled and its data was **not** cleared. Launch and UI screenshots of the release APK were therefore skipped.

---

## 3. Next Step Required From User

To install and verify the updated Doctor App on `0025565BN000479`, approve one of:
1. Uninstall the existing debug-signed `com.careid.doctor` on `0025565BN000479` (clears its local app data) and install the release-signed `app-release.apk`, **or**
2. Build and install a debug-signed production-API APK (`flutter build apk --debug --dart-define=USE_LOCAL_BACKEND=false --dart-define=USE_HOSTED_BACKEND=true`) to preserve existing app data.
