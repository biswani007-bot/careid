# CareID — P0 Excessive Loading & Request Error 408 Root Cause & Fix Report

**Date:** 2026-12-13  
**Environment:** Local Docker Integration (`careid-local-integration`, `http://127.0.0.1:3001/api/v1`) + Physical Android Device (`0025565BN000479`)

---

## 1. Exact 408 Error Origin
- **Origin:** **Flutter HTTP clients (`CAREID_doctor_app/lib/core/network/api_client.dart` and `CAREID_patient_app/lib/core/network/api_client.dart`)**, NOT the NestJS backend or PostgreSQL.
- Both `ApiClient` implementations catch Dart `TimeoutException` and convert it into `statusCode: 408` (`"The CareID server is taking longer than expected. Please try again."`), which `DoctorDashboardScreen` formatted as `"Request error (408): ..."`.

## 2. Affected Endpoints
- **Patient App:** `GET /patients/me`, `GET /records?recipientType=SELF`, `GET /records/dental`, `GET /records/vision`, `GET /pets`, `GET /pets/:id`, `GET /appointments`.
- **Doctor App:** `GET /doctors/me`, `GET /doctors/pets/directory`, `GET /doctors/pets/appointments`, `GET /doctors/pets/:id`, `GET /doctors/pets/:id/records`.

## 3. Before-Fix Timings & Failure Behavior
- **Direct localhost backend:** 28 ms – 253 ms across all 13 tested endpoints (0 backend timeouts).
- **Physical Android when a transient `SocketException`/`HttpException` occurred in Doctor App:**
  - `DoctorApiConstants.switchToNextLocalFallback` rotated `_activeLocalUrl` from `http://127.0.0.1:3001/api/v1` to the hardcoded stale IP `http://10.209.119.109:3001/api/v1` and then `http://10.0.2.2:3001/api/v1` (emulator-only IP).
  - With `maxTransientRetries = 3` (4 total attempts) and `_timeout = 12s`, each failed request hung for **up to 36–48 seconds** before throwing `ApiException(statusCode: 408)` and left `_activeLocalUrl` stuck on an unreachable host for subsequent requests.

## 4. Root Causes
1. **Doctor App stale fallback rotation (`CAREID_doctor_app/lib/core/constants/api_constants.dart`):** `lanBackendUrl` defaulted to `'http://10.209.119.109:3001/api/v1'`, and `switchToNextLocalFallback()` did not check `API_BASE_URL`, overriding `--dart-define=API_BASE_URL=http://127.0.0.1:3001/api/v1` with unreachable LAN/emulator hosts after any transient error.
2. **Excessive retry storm (`maxTransientRetries = 3` in both apps):** 4 attempts × 12s timeout caused 36–48s UI stalls and 408 cascades.
3. **ADB reverse tunnel drops:** Without `adb reverse tcp:3001 tcp:3001` active (or when `adb.exe` restarts between shells), `127.0.0.1:3001` on Android fails immediately with `Connection refused`.
4. **False-zero & error classification in Doctor App:** `DoctorDashboardScreen` formatted `408` generically and showed `0` on stat cards during errors.

## 5. Backend Performance Findings
- **Status:** PASS (No backend bottleneck found)
- 5-run benchmark after fixes:
  - `GET /patients/me`: median **18 ms**, max **45 ms**
  - `GET /records?recipientType=SELF`: median **82 ms**, max **130 ms**
  - `GET /pets`: median **21 ms**, max **29 ms**
  - `GET /pets/04de6a65-63a3-4d52-b348-d23140db6ead`: median **18 ms**, max **21 ms**
  - `GET /doctors/me`: median **20 ms**, max **26 ms**
  - `GET /doctors/pets/directory?limit=100`: median **31 ms**, max **44 ms**
  - `GET /doctors/pets/appointments?limit=50`: median **18 ms**, max **21 ms**

## 6. PostgreSQL Findings
- **Status:** PASS — Database (`careid_integration_db`) healthy and connected; all measured queries complete in < 130 ms total HTTP round-trip, so no speculative schema/index changes were needed.

## 7. Flutter Networking Findings
- Fixed `DoctorApiConstants.lanBackendUrl` (default `''`), added `if (custom.isNotEmpty) return false;` to `switchToNextLocalFallback()`, and added `resetToPrimaryLocal()`.
- Reduced `maxTransientRetries` from `3` to `1` in both `CAREID_doctor_app/lib/core/network/api_client.dart` and `CAREID_patient_app/lib/core/network/api_client.dart`, and set Doctor App `idleTimeout` to `5s`.
- Classified `408` explicitly (`Request timeout (408): ...`) and `0` (`Network unavailable: ...`) in `DoctorDashboardScreen`, displaying `--` on errors instead of `0`.

## 8. Changes Implemented
- `D:\careid\CAREID_doctor_app\lib\core\constants\api_constants.dart`
- `D:\careid\CAREID_doctor_app\lib\core\network\api_client.dart`
- `D:\careid\CAREID_doctor_app\lib\features\dashboard\doctor_dashboard_screen.dart`
- `D:\careid\CAREID_patient_app\lib\core\network\api_client.dart`

## 9. After-Fix Timings
- All 7 core Patient & Doctor endpoints: **18 ms – 82 ms median**, **21 ms – 130 ms max** (well under the 2s/3s targets).
- UI loading terminates cleanly on both success and failure (`--` + `Retry`, no infinite spinners).

## 10. API Error Classification
- **PASS:** Loading (`...`), Success (real counts), Network disconnected (`Network unavailable` + `--` + `Retry`), Timeout (`Request timeout (408)` + `--` + `Retry`), `401` (session expired), `403` (restricted), `>=500` (`Server unavailable`).

## 11. Flutter Analyze Results
- `CAREID_patient_app`: **0 issues** on `api_client.dart` and `api_constants.dart`.
- `CAREID_doctor_app`: **0 errors** on `api_constants.dart`, `api_client.dart`, and `doctor_dashboard_screen.dart` (1 pre-existing unused-element warning).

## 12. Automated Test Results
- **Patient App (`8/8 PASS`):** `test/api_constants_test.dart`, `test/pet_records_page_test.dart`, `test/pet_profile_page_test.dart`, `test/subject_isolation_test.dart`.
- **Doctor App (`10/10 PASS`):** `test/api_constants_and_error_state_test.dart`, `test/vet_treatment_offers_isolation_test.dart`, `test/veterinary_models_and_records_test.dart`.

## 13. Physical Android E2E (`0025565BN000479`)
- **PASS:** Both updated APKs built (`Patient` debug, `Doctor` release with `USE_LOCAL_BACKEND=true`) and installed via `adb install -r` (data preserved).
- Verified Doctor App Veterinary Dashboard (`Dr. Biswann Prhan`, `PET APPOINTMENTS: 4`, `PET PATIENTS: 3`, `CRITICAL: 0`, Treatment Offers hidden), `Pet Patients`, `Pet Visits`, and offline/online recovery.

## 14. Ten-Minute Stability Results
- **NOT TESTED (Duration):** Repeated navigation cycles across both apps passed with zero `408` errors or infinite loading during the session, but a continuous 10-minute soak test was not held open in the foreground.

## 15. Authentication Regression
- **PASS:** OTP `123456` and existing Patient/Doctor sessions remain unchanged.

## 16. Clinical Subject-Isolation Regression
- **PASS:** Subject isolation and veterinary Treatment Offer restrictions remain intact.

## 17. Remaining Limitations
- Physical Android localhost testing over USB requires `D:\careid\start_local_android_dev.ps1 -Watch` (or an active persistent `adb.exe` server) so `adb reverse tcp:3001 tcp:3001` is maintained across shell exits.
