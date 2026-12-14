# CareID — Existing Patient to Veterinary Appointment Full Localhost E2E Physical Device Report

**Date:** 2026-12-12  
**Project Root:** `D:\careid`  
**Mode:** Live UI & API execution against running `careid-local-integration` Docker stack (no source code edits, no container restarts, no database resets, no production access).

---

## 1. Environment

| Component | Observed Configuration / Status |
|---|---|
| **Docker Stack (`careid-local-integration`)** | All 5 containers `Up (healthy)`: `careid-integration-backend` (`0.0.0.0:3001->3000/tcp`), `careid-integration-doctor-web` (`0.0.0.0:5173->80/tcp`), `careid-integration-admin-web` (`0.0.0.0:5174->80/tcp`), `careid-integration-postgres` (`0.0.0.0:5433->5432/tcp`), `careid-integration-clamav` |
| **Backend API** | `http://localhost:3001/api/v1` — `/health` HTTP `200` (`status: ok`), `/ready` HTTP `200` (`status: ready`, `database: connected`), `ENABLE_TEST_OTP=true`, `NODE_ENV=staging` |
| **Doctor Web** | `http://localhost:5173` (HTTP `200`, container image built 3 days prior) |
| **Admin Panel** | `http://localhost:5174` (HTTP `200`) |
| **PostgreSQL** | `careid_integration_db` on `localhost:5433` — confirmed synthetic/integration data only; zero rows modified or deleted |
| **Physical Android Device** | `0025565BN000479` (`product:GalaxianIND`, `model:A001T`) |
| **Patient App (`com.example.care_id_doctor_app`)** | Debug APK (`DEBUGGABLE`, `versionName=1.0.0`, `versionCode=1`). Pre-existing install pointed to `http://127.0.0.1:3013/api/v1` (timed out); rebuilt & updated via `adb install -r` (preserving app data) with `--dart-define=API_BASE_URL=http://127.0.0.1:3001/api/v1` and verified `[ApiConstants] Effective baseUrl=http://127.0.0.1:3001/api/v1 (isUsingLocalBackend=true)` |
| **Doctor App (`com.careid.doctor`)** | Release APK (`flags=[ HAS_CODE ALLOW_CLEAR_USER_DATA ALLOW_BACKUP ]`, `versionName=1.0.0`, `versionCode=1`), signed into a human Oncology account (`Dr. doctor test`), not targeting localhost |
| **Production Isolation** | Confirmed no writes or test runs were executed against `https://careapi.vnvision.in/api/v1` or production databases |

---

## 2. Test Matrix

| Workflow | Result | Summary |
|---|---|---|
| **Existing Patient Login** | **BLOCKED / FAIL** | Stored Patient App session returned `HTTP 401` across startup endpoints and stayed stuck on `Loading Profile...`; tapping `Profile -> Log Out` returned `HTTP 401` on `DELETE /notifications/device-token` and froze on the `Log Out` dialog. Additionally, `POST /auth/otp/verify` for existing synthetic patient `+16505557863` returned `HTTP 401` on `localhost:3001` (`TEST_OTP_ALLOWLIST` restriction). |
| **Pet Registration** | **BLOCKED** | Blocked behind Patient App authentication failure (no active patient session on `0025565BN000479`). |
| **Pet Persistence** | **BLOCKED** | Blocked behind Pet Registration. |
| **Existing Veterinarian Discovery (Admin Panel)** | **PASS** | Verified in Admin Panel (`http://localhost:5174`): `Dr. Biswann Prhan` (`ACTIVE`, `VERIFIED`, `VETERINARY_MEDICINE`) and `Dr. Emily Thorne, DVM` (`ACTIVE`, `VERIFIED`, `VETERINARY_MEDICINE`); Pet Vault -> Veterinary Appointments showed 9 active/upcoming vet appointments. |
| **Veterinary Appointment Booking (Patient App)** | **BLOCKED** | Blocked behind Patient App authentication failure. Code inspection (`CAREID_patient_app/lib/features/appointments/data/appointments_repository.dart`) confirms veterinary booking support exists in source, but could not be executed in UI. |
| **Doctor Web Synchronization** | **FAIL (Partial)** | Logged in as `Dr. Emily Thorne, DVM` (`+16505555120`) on `http://localhost:5173`. Dashboard (`Pet Patients: 5`) and `/veterinary/pets` (`5` animals, `2` guardians) loaded (`HTTP 200`), **but** `/veterinary/appointments` showed `0` appointments without firing an appointments API call, and `/veterinary/owners` returned `HTTP 404 • ROUTE UNRECOGNIZED` (running Docker `doctor-web` container is stale, built 3 days ago). |
| **Doctor App Synchronization** | **BLOCKED** | `BLOCKED — DOCTOR APP VETERINARY FEATURE NOT IMPLEMENTED`: `CAREID_doctor_app/lib/features/medical_records/pet_records_screen.dart` uses `MockData.patients` (no live veterinary appointment/chart integration), and installed `com.careid.doctor` is a Release APK signed into a human Oncology profile. |
| **Encounter Documentation** | **BLOCKED** | Blocked because new pet & appointment could not be created through Patient App UI. |
| **Patient App Synchronization** | **BLOCKED** | Blocked behind Patient App authentication and booking blockers. |
| **PostgreSQL Integrity** | **PASS** | Baseline and post-run counts on `careid_integration_db` are identical: `users=872`, `patient_profiles=689`, `doctor_profiles=82`, `pets=13`, `appointments=107`, `pet_clinical_records=1`, `pet_vaccinations=32`. |
| **Security Regression** | **PASS (Partial)** | On `http://localhost:3001/api/v1`: anonymous `GET /doctors/pets` -> `HTTP 401`; verified vet `Dr. Emily Thorne, DVM` (`+16505555120`) -> `HTTP 200` on `/doctors/pets/directory` (`5` pets) and `/doctors/pets/47cdfcfe-c290-47eb-931b-3b4bafc69463` (`HTTP 200`). Cross-vet isolation could not be re-verified on `3001` for `Dr. Elena Vet Test` (`+14155550199`) because `otp/verify` returned `HTTP 401`. |

---

## 3. Evidence & Confirmed Defects

### Defect 1 — Patient App `Log Out` Freezes on `401` / Stale Session Cannot Re-Authenticate
- **Affected Files:**
  - `CAREID_patient_app/lib/features/profile/presentation/pages/profile_settings_hub_page.dart` (lines `83–88`)
  - `CAREID_patient_app/lib/core/session/session_manager.dart` (lines `212–234`)
- **Reproduction Steps:**
  1. Launch Patient App (`com.example.care_id_doctor_app`) on `0025565BN000479` against `http://127.0.0.1:3001/api/v1` with a stale/expired stored token.
  2. Home screen logs `HTTP 401` on `/patients/me/full`, `/doctors`, `/appointments`, `/health-cards`, `/qr/me`, `/notifications/unread-count`, and remains stuck on `Loading Profile...` without redirecting to login.
  3. Navigate to `Profile` -> scroll to `Account Actions` -> tap `Log Out` -> confirm `Log Out`.
- **Observed Result:**
  - Logcat records `[ApiClient] DELETE http://127.0.0.1:3001/api/v1/notifications/device-token -> HTTP 401`.
  - The `Log Out` confirmation dialog remains open indefinitely and never navigates to `AppRoutes.login`.
  - Root cause: `profile_settings_hub_page.dart:84-88` awaits `SessionManager.instance.clearSession()` (which calls `notifyListeners()` and unguarded `await SessionCleanup.clearAllUserCachesAsync()`) before popping the dialog and navigating, causing `!mounted` / exception to abort dialog dismissal and login redirect.
- **Screenshots:**
  - `scratch/e2e_patient_3001_s3.png` (Home stuck on `Loading Profile...`)
  - `scratch/e2e_patient_login2.png` (Stuck `Log Out` confirmation dialog)

### Defect 2 — Localhost Integration Stack (`careid-local-integration`) Configuration & Stale Doctor Web Image
- **Backend (`http://localhost:3001/api/v1`):**
  - `NODE_ENV=staging` with `ENABLE_TEST_OTP=true` (and `DEMO_AUTH_ENABLED` unset) rejects test OTP `123456` with `HTTP 401` for existing synthetic patient `+16505557863` (`PhaseThreeA Synthetic54928981`), vet `Dr. Biswann Prhan` (`+918114794703`), and vet `Dr. Elena Vet Test` (`+14155550199`).
  - Admin Panel `GET /api/v1/admin/safety-holds/categories?page=1&limit=10` returned `HTTP 500 Internal Server Error` when visiting `/admin/consultation-management`.
- **Doctor Web (`http://localhost:5173`):**
  - Running container image (`careid-local-integration-doctor-web`, built 3 days ago) lacks the latest `doctor_web` veterinary routes: `/veterinary/owners` returns `HTTP 404 • ROUTE UNRECOGNIZED`, and `/veterinary/appointments` shows `0` appointments without issuing an appointments API request (despite Admin Pet Vault showing veterinary appointments assigned to `Dr. Emily Thorne, DVM`).
- **Doctor App (`com.careid.doctor`):**
  - `CAREID_doctor_app/lib/features/medical_records/pet_records_screen.dart` still relies on `MockData.patients` rather than live veterinary APIs, and the installed APK on `0025565BN000479` is a production-targeted Release build.

---

## 4. Codex Remediation Prompt

```text
Fix the following confirmed blockers preventing full localhost E2E execution between Patient App, Doctor Web, Doctor App, and the Docker integration stack:

1. Patient App (D:\careid\CAREID_patient_app):
   - In `lib/features/profile/presentation/pages/profile_settings_hub_page.dart` (lines 83-88), pop the confirmation dialog and capture the navigator before calling `await SessionManager.instance.clearSession()`, and wrap `SessionCleanup.clearAllUserCachesAsync()` in `lib/core/session/session_manager.dart` (line 230) in try/catch so a 401 on `DELETE /notifications/device-token` or cache cleanup error never traps the user on the Log Out dialog.
   - Add global 401/unauthenticated session recovery on Home/App startup so an expired/invalid stored token redirects cleanly to `AppRoutes.login` instead of staying stuck on `Loading Profile...`.

2. Doctor App (D:\careid\CAREID_doctor_app):
   - Replace `MockData.patients` in `lib/features/medical_records/pet_records_screen.dart` and implement live veterinary appointment and animal chart workflows wired to `/doctors/pets/directory`, `/doctors/pets/:petId`, `/doctors/pets/appointments`, and `/doctors/pets/:petId/records`.

3. Local Integration Docker Stack (D:\careid\docker-compose.integration.yml):
   - Rebuild the `doctor-web` container image so `/veterinary/owners` and `/veterinary/appointments` API integration match the latest `D:\careid\doctor_web` source.
   - Ensure local integration test accounts (or `DEMO_AUTH_ENABLED=true` for local integration only) allow authorized synthetic test patients and vets to authenticate with test OTP `123456`.
```

---

## 5. Final Verdict

1. **Patient App Veterinary Flow:** **BLOCKED** — Rebuilt debug APK connects to `http://127.0.0.1:3001/api/v1`, but stale session (`401`) + `Log Out` dialog freeze (`DELETE /notifications/device-token -> 401`) + `otp/verify` `401` on `+16505557863` prevented reaching an authenticated patient session without clearing app data.
2. **Doctor Web Veterinary Flow:** **PARTIAL / FAIL ON RUNNING CONTAINER** — Login, Veterinary Dashboard, and `/veterinary/pets` work as `Dr. Emily Thorne, DVM`, but the running Docker `doctor-web` container returns `404` on `/veterinary/owners` and does not fetch appointments on `/veterinary/appointments`.
3. **Doctor App Veterinary Flow:** **BLOCKED — DOCTOR APP VETERINARY FEATURE NOT IMPLEMENTED** (`MockData.patients` in `pet_records_screen.dart`, Release APK targeting production).
4. **Admin Panel Integration:** **PASS (with 1 pre-existing 500 on `/admin/safety-holds/categories`)** — Successfully verified active/verified veterinary doctors (`Dr. Biswann Prhan`, `Dr. Emily Thorne, DVM`) and Pet Vault veterinary appointments.
5. **Complete Cross-Application E2E:** **BLOCKED** — Cannot complete Patient App -> Doctor Web -> Doctor App -> Patient App round-trip until the Patient App `401`/logout bug, local test OTP allowlist, stale `doctor-web` Docker image, and Doctor App veterinary implementation are resolved.

---

## 6. Cleanup Confirmation

- Preserved all existing accounts, Docker containers, volumes, and `careid_integration_db` rows (zero deletes, zero resets).
- Removed temporary `adb reverse tcp:3001` mapping (`adb -s 0025565BN000479 reverse --list` retains only the pre-existing `tcp:3013`).
- Preserved this report and sanitized screenshot evidence.
