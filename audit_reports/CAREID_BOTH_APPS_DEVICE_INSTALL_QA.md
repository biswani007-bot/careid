# CareID — Both Updated Android Apps Build, Install & Smoke QA

**Date:** 2026-12-19  
**Device Serial:** `0025565BN000479` (`A001T`, `arm64-v8a`)  
**Production API:** `https://careapi.vnvision.in/api/v1` (Health check: `HTTP 200`)  
**Flutter:** `3.47.2` (stable)  
**Production Packages Untouched:** `com.careid.doctor` (`versionCode=2011`), `com.example.care_id_doctor_app` (`versionCode=11`)

---

## 1. Build & Artifact Matrix

| App | Package ID | Variant | Signing | FCM (`google-services`) | APK Path | Size | Build Result |
|---|---|---|---|---|---|---|---|
| **Doctor (Isolated Test)** | `com.careid.doctor.localtest` | `release` (`android-arm64`) | Debug keystore (matches installed test app) | **Disabled** (skipped for isolated package ID) | `D:\careid\audit_reports\local_test_builds\careid_doctor_prodapi_isolated_release.apk` | `43,547,484` bytes (`41.5 MB`) | **PASS** (`223.1s`) |
| **Patient (Isolated Test)** | `com.careid.patient.localtest` | `release` (`android-arm64`) | Debug keystore (matches installed test app) | **Disabled** (skipped for isolated package ID) | `D:\careid\audit_reports\local_test_builds\careid_patient_prodapi_isolated_release.apk` | `54,214,901` bytes (`51.7 MB`) | **PASS** (`317.2s`) |

**Compile-time API flags used for both builds:**
```text
--android-project-arg=localTestBuild=true
--dart-define=USE_LOCAL_BACKEND=false
--dart-define=USE_HOSTED_BACKEND=true
--dart-define=API_BASE_URL=https://careapi.vnvision.in/api/v1
```

---

## 2. Device Installation Verification (`adb -s 0025565BN000479`)

| Package | `versionCode` | Flags | Role | Result |
|---|---|---|---|---|
| `com.careid.doctor` | `2011` | `HAS_CODE ALLOW_CLEAR_USER_DATA ALLOW_BACKUP` | Production Doctor | **PASS (Untouched)** |
| `com.example.care_id_doctor_app` | `11` | `HAS_CODE ALLOW_CLEAR_USER_DATA ALLOW_BACKUP LARGE_HEAP` | Production Patient | **PASS (Untouched)** |
| `com.careid.doctor.localtest` | `1` | `HAS_CODE ALLOW_CLEAR_USER_DATA ALLOW_BACKUP` | Isolated Doctor (`release`) | **PASS (`adb install -r` Success)** |
| `com.careid.patient.localtest` | `1` | `HAS_CODE ALLOW_CLEAR_USER_DATA ALLOW_BACKUP LARGE_HEAP` | Isolated Patient (`release`) | **PASS (`adb install -r` Success)** |

---

## 3. Launch & Smoke Test Results

| Check | Doctor (`com.careid.doctor.localtest`) | Patient (`com.careid.patient.localtest`) |
|---|---|---|
| Clean launch (`monkey` + `topResumedActivity`) | **PASS** (`com.careid.doctor.MainActivity`) | **PASS** (`com.example.care_id_doctor_app.MainActivity`) |
| Startup UI renders cleanly (no crash) | **PASS** (`both_doc_launch.png` — `Swipe to start`) | **PASS** (`both_pat_launch.png` — `Welcome Back` OTP login) |
| Authenticated login / post-login screens | **NOT_TESTED** (requires interactive OTP sign-in with production account) | **NOT_TESTED** (requires interactive OTP sign-in with production account) |
| FCM push notifications | **NOT_VERIFIED** (disabled for isolated package IDs) | **NOT_VERIFIED** (disabled for isolated package IDs) |

### Screenshots
- `D:\careid\audit_reports\local_test_screenshots\both_doc_launch.png` (`1,861,968` bytes)
- `D:\careid\audit_reports\local_test_screenshots\both_pat_launch.png` (`669,939` bytes)

---

## 4. Remaining Notes
- Both `android/app/build.gradle.kts` files only apply `com.google.gms.google-services` and `release` signing when `localTestBuild` is NOT `true`, so production builds remain completely unchanged.
- No production bookings, records, or app data were modified or cleared.
