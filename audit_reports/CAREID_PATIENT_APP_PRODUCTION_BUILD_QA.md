# CareID — Patient App Production Build QA

**Date:** `2026-12-20`  
**Device:** `0025565BN000479` (`arm64-v8a`)  
**API:** `https://careapi.vnvision.in/api/v1`  
**Isolated Release APK:** `D:\careid\audit_reports\local_test_builds\careid_patient_prodapi_isolated_release.apk` (`54,214,901` bytes / `51.7 MB`)  
**Installed Package:** `com.careid.patient.localtest` (`versionCode=1`, non-debuggable `release`)  
**Production Package:** `com.example.care_id_doctor_app` (`versionCode=11`) — **UNTOUCHED**

| Check | Status | Evidence |
|---|---|---|
| `flutter build apk --release` (`-PlocalTestBuild=true`) | **PASS** | `317.2s`, `51.7 MB`, `com.careid.patient.localtest` |
| `adb install -r` (no data cleared) | **PASS** | `Success`; `com.example.care_id_doctor_app` (`11`) untouched |
| Clean launch | **PASS** | `both_pat_launch.png` (`Welcome Back` OTP login) |
| FCM (`google-services`) | **NOT_VERIFIED** | Intentionally disabled for isolated package ID |
| Authenticated OTP sign-in & live booking | **NOT_TESTED** | Avoided creating synthetic bookings on production |
