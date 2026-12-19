# CareID — Patient & Doctor Apps Production API Build & Install QA Report

**Date:** 2026-12-17  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Flutter Version:** `3.47.2` (stable, Dart `3.13.2`)  
**Connected Device:** `0025565BN000479` (`A001T`, authorized)

---

## 1. Production API Health Check

- `GET https://careapi.vnvision.in/api/v1/health` → **HTTP 200** (`{"status":"ok","service":"HVAPI Backend"}`).

---

## 2. Configuration & Build Verification

Both apps use `ApiConstants.baseUrl` with `hostedBackendUrl = 'https://careapi.vnvision.in/api/v1'` when `kReleaseMode` is `true` and `USE_LOCAL_BACKEND=false`:
- Patient App: `D:\careid\CAREID_patient_app\lib\core\network\api_constants.dart`
- Doctor App: `D:\careid\CAREID_doctor_app\lib\core\constants\api_constants.dart`

| App | Package ID | `flutter analyze --no-fatal-infos --no-fatal-warnings` | Release Build (`--release --dart-define=USE_LOCAL_BACKEND=false`) | APK Path & Size |
|---|---|---|---|---|
| **Patient App** | `com.example.care_id_doctor_app` | **1 pre-existing test error** (`test/features/insurance/treatment_offer_flow_test.dart:11:7` missing `downloadOfferPdfBytes`/`downloadOfferPdfFile` on test mock); **0 errors in `lib/`** | **PASS** (226.7s) | `D:\careid\CAREID_patient_app\build\app\outputs\flutter-apk\app-release.apk` (100.3 MB) |
| **Doctor App** | `com.careid.doctor` | **PASS** (0 errors, 37 info/warning diagnostics) | **PASS** (178.3s) | `D:\careid\CAREID_doctor_app\build\app\outputs\flutter-apk\app-release.apk` (101.8 MB) |

---

## 3. APK Signing Verification

Verified with `apksigner verify --print-certs`:
- **Patient App (`app-release.apk`):**
  - Signer DN: `CN=CareID Patient, OU=Mobile, O=CareID, L=Bengaluru, ST=KA, C=IN`
  - SHA-256: `30b4790de34b9f0db47207045403b62933bed334ff2af8b014c6a37df7ecabef`
- **Doctor App (`app-release.apk`):**
  - Signer DN: `CN=CareID Doctor, OU=Mobile, O=CareID, L=Bengaluru, ST=KA, C=IN`
  - SHA-256: `e70d81149dd8dd0a18febb381a3f0624135c7152f77d47773a89ce1d5d130dc2`

---

## 4. Installation & Launch Status — BLOCKED BY SIGNING CONFLICT

Both `adb -s 0025565BN000479 install -r` commands failed because the existing apps on `0025565BN000479` are signed with a different (debug) certificate than the release keystores in `android/key.properties`:

- **Patient App (`com.example.care_id_doctor_app`):**  
  `Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE: Existing package com.example.care_id_doctor_app signatures do not match newer version; ignoring!]`
- **Doctor App (`com.careid.doctor`):**  
  `Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE: Existing package com.careid.doctor signatures do not match newer version; ignoring!]`

Per instructions (*"Do not uninstall existing apps. Do not clear application data. Do not remove saved patient information. If signing certificates differ, stop and report the conflict instead of uninstalling"*), neither app was uninstalled or cleared, and launch/runtime verification of the release APKs on `0025565BN000479` is **BLOCKED** pending user decision.

---

## 5. Next Step Required From User

To install and verify the release-signed production APKs on `0025565BN000479`, choose one of:
1. Approve uninstalling the existing debug-signed `com.example.care_id_doctor_app` and `com.careid.doctor` packages on `0025565BN000479` (note: this clears local app data on the device), then run `adb install` for both release APKs; **or**
2. Build with `--dart-define=USE_LOCAL_BACKEND=false --dart-define=USE_HOSTED_BACKEND=true` as debug-signed APKs if you want to keep existing debug-signed app data intact during testing.
