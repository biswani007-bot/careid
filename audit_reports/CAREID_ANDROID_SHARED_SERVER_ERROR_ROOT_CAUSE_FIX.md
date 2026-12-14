# CareID — P0 Shared Android Server Error Root Cause & Fix Report

**Date:** 2026-12-13  
**Environment:** Local Docker Integration (`careid-local-integration`, `http://127.0.0.1:3001/api/v1`) + Physical Android Device (`0025565BN000479`)

---

## 1. Exact Root Cause
1. **Primary Shared Transport Root Cause:** Both installed Android apps target `http://127.0.0.1:3001/api/v1` over USB `adb reverse tcp:3001 tcp:3001`. Whenever `adb reverse --remove-all` was executed at the end of prior test runs, or the ADB daemon restarted, or the USB connection dropped, `adb reverse --list` became empty. On Android, `127.0.0.1:3001` then resolved to the phone's own loopback interface with no listener (`SocketException: Connection refused`, status `0`).
2. **Local Tooling Gap:** `D:\careid\start_doctor_app_dev.ps1` hardcoded an old device serial (`efe59a450606`), and no unified watcher script existed to verify both apps' connectivity and automatically restore `adb reverse tcp:3001 tcp:3001` when ADB restarts or USB reconnects.
3. **Client Error Classification & False-Zero Bug:**
   - Doctor App (`doctor_dashboard_screen.dart`) previously formatted `ApiException(statusCode: 0)` as `"Server error (0): Unable to reach CareID server..."` and showed `PET APPOINTMENTS: 0` / `PET PATIENTS: 0` during network failures.
   - Patient App (`api_constants.dart`) lacked `&& !_explicitLocal` on `kReleaseMode` checks (unlike Doctor App).

## 2. Whether ADB Reverse Mapping Was Missing
- **Yes.** Initial reproduction (`adb -s 0025565BN000479 reverse --list`) returned empty, and both apps immediately displayed connection errors. Restoring `adb -s 0025565BN000479 reverse tcp:3001 tcp:3001` recovered both apps without rebuilding.

## 3. Docker Backend Health
- **Status:** PASS
- `careid-local-integration` containers (`backend`, `postgres`, `doctor-web`, `admin-web`, `clamav`) all `healthy`.
- Host `127.0.0.1:3001` listening (`LISTENING`).
- `GET http://127.0.0.1:3001/api/v1/health` -> `200 OK` (`status: "ok"`).
- `GET http://127.0.0.1:3001/api/v1/ready` -> `200 OK` (`status: "ready", database: "connected"`).

## 4. Patient App Effective API URL
- **Effective URL:** `http://127.0.0.1:3001/api/v1` (`ApiConstants.isUsingLocalBackend == true` in debug/test mode; verified via `api_constants_test.dart` and live requests).

## 5. Doctor App Effective API URL
- **Effective URL:** `http://127.0.0.1:3001/api/v1` (built with `--release --dart-define=USE_LOCAL_BACKEND=true --dart-define=API_BASE_URL=http://127.0.0.1:3001/api/v1`; verified via `api_constants_and_error_state_test.dart` and live veterinary dashboard/appointments/pets data).

## 6. Failing API Requests (During Reproduction)
- **Patient App:** `GET http://127.0.0.1:3001/api/v1/insurance` / `GET http://127.0.0.1:3001/api/v1/pets` -> Client `SocketException` (`Connection refused`), status `0` -> `"Unable to reach CareID server. Please check your connection and try again."`.
- **Doctor App:** `GET http://127.0.0.1:3001/api/v1/doctors/me`, `GET http://127.0.0.1:3001/api/v1/doctors/pets/directory`, `GET http://127.0.0.1:3001/api/v1/doctors/pets/appointments` -> Client `SocketException` (`Connection refused`), status `0` -> previously `"Server error (0): Unable to reach CareID server..."`, now `"Network unavailable: Unable to reach CareID server. Please check your connection and try again."`.

## 7. Fix Implemented
1. **Doctor App Error Classification & No False Zeros (`doctor_dashboard_screen.dart`):**
   - Separated `e.statusCode == 0` (`Network unavailable: ...`) from `e.statusCode >= 500` (`Server unavailable (...)`) and `4xx` (`Request error (...)`).
   - Updated `todayCountDisplay`, `referralsCountDisplay`, and `criticalCountDisplay` to render `'...'` while loading and `'--'` on `_dashboardError != null || _appointmentsError != null` instead of `'0'` (also removed hardcoded `'0'` on `PET APPOINTMENTS` for veterinarians, so live count `4` displays).
2. **Patient App Release-Override Parity (`CAREID_patient_app/lib/core/network/api_constants.dart`):**
   - Added `&& !_explicitLocal` to `kReleaseMode` guards to match Doctor App while keeping production builds pointing to `https://careapi.vnvision.in/api/v1` by default.

## 8. Durable Development Connectivity Approach
- Created `D:\careid\start_local_android_dev.ps1` and updated `D:\careid\start_doctor_app_dev.ps1` to delegate to it:
  - Checks Docker `careid-local-integration` health and `/api/v1/ready` (`database: "connected"`), starting Compose if needed.
  - Dynamically detects any authorized Android device (no hardcoded `efe59a450606`).
  - Establishes `adb reverse tcp:3001 tcp:3001` and verifies active mapping (uses device `curl` when available).
  - Supports `-App Both|Patient|Doctor|TunnelOnly` and `-Watch` mode to automatically restore `adb reverse tcp:3001 tcp:3001` if ADB restarts or USB reconnects.

## 9. Files Changed
- `D:\careid\start_local_android_dev.ps1` (new)
- `D:\careid\start_doctor_app_dev.ps1`
- `D:\careid\CAREID_doctor_app\lib\features\dashboard\doctor_dashboard_screen.dart`
- `D:\careid\CAREID_doctor_app\test\api_constants_and_error_state_test.dart` (new)
- `D:\careid\CAREID_patient_app\lib\core\network\api_constants.dart`
- `D:\careid\CAREID_patient_app\test\api_constants_test.dart` (new)

## 10. Build and Test Results
- **Patient App (`D:\careid\CAREID_patient_app`):**
  - `flutter analyze`: **PASS** (`0` issues on modified files)
  - `flutter test test/api_constants_test.dart test/pet_records_page_test.dart test/pet_profile_page_test.dart test/subject_isolation_test.dart`: **8/8 PASS**
- **Doctor App (`D:\careid\CAREID_doctor_app`):**
  - `flutter analyze`: **PASS** (`0` errors)
  - `flutter test test/api_constants_and_error_state_test.dart test/vet_treatment_offers_isolation_test.dart test/veterinary_models_and_records_test.dart`: **10/10 PASS**
  - `flutter build apk --release --dart-define=USE_LOCAL_BACKEND=true --dart-define=API_BASE_URL=http://127.0.0.1:3001/api/v1`: **PASS** (`101.3MB`), installed via `adb install -r` (data preserved).

## 11. Physical Android Screenshots
- Offline reproduced error (`Doctor App` with `--` and `Network unavailable`):
  - `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\s3_doctor_offline.png`
  - `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\s3_doctor_online.png`
- Recovered Doctor App (`PET APPOINTMENTS: 4`, `PET PATIENTS: 3`, `CRITICAL: 0`):
  - `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\s3_doctor_live_ok2.png`
- Recovered Patient App (`Insurance` + `PhaseThreeA Synthetic54928981`):
  - `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\s3_patient_online.png`

## 12. Connectivity Recovery Results
- **PASS:** Removing `adb reverse` triggered `Network unavailable: Unable to reach CareID server...` with `--` (not `0`); running `start_local_android_dev.ps1` restored `adb reverse tcp:3001 tcp:3001`, and both Patient App (`Insurance`: `VALOR HEALTH PLAN`, `APEX HEALTH CARE`) and Doctor App (`PET APPOINTMENTS: 4`, `PET PATIENTS: 3`, `Dr. Biswann Prhan`) recovered without reinstalling APKs.

## 13. Authentication Regression
- **PASS:** No auth/OTP/JWT files were modified; both existing sessions (`PhaseThreeA Synthetic54928981` and `Dr. Biswann Prhan`) remained intact.

## 14. Veterinary Clinical Isolation Regression
- **PASS:** `Create Treatment Offer`, `Treatment Offers`, and `Accepted Treatment Offers Queue` remain hidden for `Dr. Biswann Prhan`; `10/10` Doctor App tests and `8/8` Patient App tests pass.

## 15. Remaining Limitations
- Physical Android local integration against `127.0.0.1:3001` requires an active USB ADB reverse tunnel (`adb reverse tcp:3001 tcp:3001`). Note that in Windows sandboxed shell environments where `adb.exe` terminates when a subshell exits, `adb reverse` must be kept alive by running `D:\careid\start_local_android_dev.ps1 -Watch` in a persistent PowerShell window (or Android Studio's ADB daemon) while testing on the device.
