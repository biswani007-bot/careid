# CareID — Doctor App Production Build & Schedule Fix QA

**Date:** `2026-12-20`  
**Device:** `0025565BN000479` (`arm64-v8a`)  
**API:** `https://careapi.vnvision.in/api/v1`  
**Isolated Release APK:** `D:\careid\audit_reports\local_test_builds\careid_doctor_prodapi_isolated_release.apk` (`43,547,484` bytes / `41.5 MB`)  
**Installed Package:** `com.careid.doctor.localtest` (`versionCode=1`, non-debuggable `release`)  
**Production Package:** `com.careid.doctor` (`versionCode=2011`) — **UNTOUCHED**

## Root Cause of Missing `Availability` / `Live Queue` Buttons
- Both buttons **ARE** present in `lib/features/appointments/appointments_overview_screen.dart:513-515` (`if (!_isVeterinarian) _buildSmartQueueActionsRow(context)`) and compiled into `com.careid.doctor.localtest` (`41.5 MB`).
- They were absent only in the older untouched `com.careid.doctor` (`versionCode=2011`) APK built prior to the navigation fix (or when signed in as a veterinarian account where human-doctor SmartQueue is intentionally hidden).

| Check | Status | Evidence |
|---|---|---|
| `Schedule` `Availability` + `Live Queue` source check | **PASS** | Confirmed lines `513–515`, `776–830` |
| `flutter build apk --release` (`-PlocalTestBuild=true`) | **PASS** | `223.1s`, `41.5 MB`, `com.careid.doctor.localtest` |
| `adb install -r` (no data cleared) | **PASS** | `Success`; `com.careid.doctor` (`2011`) untouched |
| Clean launch | **PASS** | `both_doc_launch.png` (`MainActivity`) |
| FCM (`google-services`) | **NOT_VERIFIED** | Intentionally disabled for isolated package ID |
| Authenticated OTP sign-in | **NOT_TESTED** | Ready for interactive sign-in |
