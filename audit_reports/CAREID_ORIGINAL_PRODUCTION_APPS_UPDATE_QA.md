# CareID — Original Production Android Apps Update QA Report

**Date:** `2026-12-20`  
**Device Serial:** `0025565BN000479` (`A001T`, `arm64-v8a`)  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Build Mode:** Official production `release` (NO `-PlocalTestBuild`, real release keystores, real Firebase `google-services.json`)

---

## 1. In-Place Production Update Matrix

| App | Package ID | Previous `versionCode` | New `versionCode` | Signing Signature (Match) | APK Path & Size | Install Result |
|---|---|---|---|---|---|---|
| **Doctor App** | `com.careid.doctor` | `2011` | **`2012`** (`1.0.0`) | `[47bf44d9]` (**EXACT MATCH**) | `D:\careid\release_builds\doctor_app\CareID_Doctor_ARM64_Release.apk` (`43,550,280` bytes / `41.5 MB`) | **PASS (`adb install -r` Success)** |
| **Patient App** | `com.example.care_id_doctor_app` | `11` | **`12`** (`1.0.0`) | `[aeff44f]` (**EXACT MATCH**) | `D:\careid\release_builds\patient_app\CareID_Patient_ARM64_Release.apk` (`54,217,693` bytes / `51.7 MB`) | **PASS (`adb install -r` Success)** |

---

## 2. Firebase & API Verification

- **API Flags:** `--dart-define=USE_LOCAL_BACKEND=false --dart-define=USE_HOSTED_BACKEND=true --dart-define=API_BASE_URL=https://careapi.vnvision.in/api/v1`
- **Firebase `google-services.json`:** Matches `com.careid.doctor` and `com.example.care_id_doctor_app` cleanly (`com.google.gms.google-services` enabled).
- **Zero uninstalls, zero data cleared, zero `-d` downgrades.**

---

## 3. Physical Device Verification (`0025565BN000479`)

| Check | Doctor (`com.careid.doctor` `2012`) | Patient (`com.example.care_id_doctor_app` `12`) |
|---|---|---|
| Clean launch (`topResumedActivity`) | **PASS** (`com.careid.doctor/.MainActivity`) | **PASS** (`com.example.care_id_doctor_app/.MainActivity`) |
| Existing login session preserved | **PASS** (`Dr. Victor Van Doom` / Orthopedics dashboard) | **PASS** (`Biswaswagat Pradhan` Digital Health ID dashboard) |
| Live production API connectivity | **PASS** (`Upcoming 1`, `Completed 2`, `Cancelled 1`) | **PASS** (profile & health card loaded) |
| Schedule `Availability` & `Live Queue` buttons | **PASS** (confirmed in UI dump & `prod_doc_schedule_2012.png`) | N/A |
| Startup crashes | **PASS (None)** | **PASS (None)** |

### Captured Screenshots
- `D:\careid\audit_reports\local_test_screenshots\prod_doc_2012.png`
- `D:\careid\audit_reports\local_test_screenshots\prod_doc_schedule_2012.png`
- `D:\careid\audit_reports\local_test_screenshots\prod_pat_12.png`

---

## 4. Remaining Notes
- No real patient appointments or records were modified during smoke testing.
- Both original production packages are up to date, release-signed, Firebase-enabled, and running live against `https://careapi.vnvision.in/api/v1`.
