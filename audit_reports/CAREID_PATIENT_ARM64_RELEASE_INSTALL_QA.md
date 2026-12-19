# CareID Patient App — ARM64 Production Release APK Build & Install QA Report

**Date:** 2026-12-18  
**Project:** `D:\careid\CAREID_patient_app`  
**Target Device:** `0025565BN000479` (`A001T`, `arm64-v8a`)  
**Status:** **BLOCKED ON INSTALLATION (`INSTALL_FAILED_UPDATE_INCOMPATIBLE` — Signing Certificate Conflict)**

---

## 1. Pre-Build & Production API Verification

- **Package ID (`android/app/build.gradle.kts`):** `com.example.care_id_doctor_app`
- **Version (`pubspec.yaml`):** `1.0.0+1` (`versionName=1.0.0`, `versionCode=1`)
- **Production API (`lib/core/network/api_constants.dart`):**
  - `hostedBackendUrl = 'https://careapi.vnvision.in/api/v1'`
  - Release build compiled with `--dart-define=USE_LOCAL_BACKEND=false` selects `https://careapi.vnvision.in/api/v1` (`isUsingLocalBackend == false`).
- **Release Signing Config:** `D:\careid\CAREID_patient_app\android\key.properties` present, pointing to `D:\careid\CAREID_patient_app\android\app\careid-patient-release.jks`.
- **Disk Space (`D:\`):** `102,938,103,808` bytes (~95.87 GiB) free.

---

## 2. Flutter Verification Results

- **`flutter pub get`:** Succeeded.
- **`flutter analyze`:** `830` total analyzer issues; **0 errors in `lib/`**, `1` pre-existing error in `test/features/insurance/treatment_offer_flow_test.dart:11:7` (`non_abstract_class_inherits_abstract_member` for `TreatmentOfferApiService.downloadOfferPdfBytes` / `downloadOfferPdfFile`).
- **Targeted Test (`flutter test test/api_constants_test.dart`):** `1/1` passed.
- **Full `flutter test`:** Reached `+72 -9` before stalling on E2E tier-3 tests (canceled after 5+ minutes); not reported as passing.

---

## 3. Built Release APK Details

- **Command:** `flutter build apk --release --target-platform android-arm64 --dart-define=USE_LOCAL_BACKEND=false`
- **Build Result:** Succeeded in `241.9s` (`MaterialIcons-Regular.otf` tree-shaken by 97.3%).
- **Output Path:** `D:\careid\release_builds\patient_app\CareID_Patient_ARM64_Release.apk`
- **Size:** `53,955,709` bytes (`51.46 MiB`)
- **SHA-256:** `3276922DEC6F51FC9144C208A8CB6B0E761C0506B3A0441E6F9DA52B201C1B65`

---

## 4. Device Installation & Signing Conflict

- **Connected Device:** `0025565BN000479` (`product:GalaxianIND model:A001T device:Galaxian`, `arm64-v8a`)
- **Existing Installed App:** `package:com.example.care_id_doctor_app` (`versionCode=1`, `versionName=1.0.0`, `apkSigningVersion=2`, `signatures=[cdd9f0c5]`)
  - Local debug keystore (`%USERPROFILE%\.android\debug.keystore`): `Owner: C=US, O=Android, CN=Android Debug`, `SHA1: 2D:C6:3A:24:77:85:36:C9:57:F3:A2:BB:DB:BB:49:ED:CA:C6:4F:A2`, `SHA256: BC:9E:91:72:B5:E3:08:F8:8F:73:DB:83:7B:A8:4C:41:F7:94:5D:2E:17:93:9C:ED:1B:04:E2:8F:AB:BE:EA:D1`.
- **New Release APK Keystore:** `D:\careid\CAREID_patient_app\android\app\careid-patient-release.jks`
- **Install Command:** `adb -s 0025565BN000479 install -r "D:\careid\release_builds\patient_app\CareID_Patient_ARM64_Release.apk"`
- **Result:**
  ```text
  Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE: Existing package com.example.care_id_doctor_app signatures do not match newer version; ignoring!]
  ```
- **Action Taken:** Stopped without uninstalling or clearing application data, per strict instructions.

---

## 5. Pending Verification (Blocked by Signing Conflict)

- Device launch, splash/login/OTP UI checks, Logcat inspection, and screenshot capture of the new release build on `0025565BN000479` could not be performed until the signing mismatch is resolved via explicit user approval:
  1. **Option 1 (Recommended for Release APK):** Authorize uninstalling the existing debug-signed `com.example.care_id_doctor_app` on `0025565BN000479` and installing the release-signed `CareID_Patient_ARM64_Release.apk`.
  2. **Option 2 (Preserve App Data):** Build and install with `--debug --dart-define=USE_LOCAL_BACKEND=false --dart-define=USE_HOSTED_BACKEND=true` using the matching debug keystore.
