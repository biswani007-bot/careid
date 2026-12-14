# CareID — Existing Docker Unified OTP Authentication Fix & E2E Report

**Date:** 2026-12-13  
**Project Root:** `D:\careid`  
**Docker Project:** `careid-local-integration` (`127.0.0.1:3001/api/v1`, `127.0.0.1:5173`, `127.0.0.1:5174`, `127.0.0.1:5433`)  
**Physical Android Device:** `0025565BN000479` (`A001T` / `GalaxianIND`)

---

## 1. Root Cause & Implemented Fix

### Root Cause
In `D:\careid\backend\src\modules\auth\application\use-cases\auth.service.ts`:
- `generateSecureOtp(localPatientOtp)` previously generated a random 6-digit code excluding `123456` whenever `localPatientOtp` was `false`, ignoring `ENABLE_TEST_OTP` and `TEST_OTP_CODE`.
- `verifyOtp(..., localPatientOtp = false)` explicitly rejected `123456` (`!localPatientOtp && dto.otpCode === LOCAL_PATIENT_OTP_CODE`).
- Meanwhile, `D:\careid\docker-compose.integration.yml` ran with `NODE_ENV: staging` and `ports: - "3001:3000"` (`0.0.0.0:3001`).

### Fix Applied
1. **`D:\careid\backend\src\modules\auth\application\use-cases\auth.service.ts`**:
   - Added `getDevelopmentTestOtpCode()`, which returns `TEST_OTP_CODE` (`123456`) **only** when `NODE_ENV === 'development'`, `APP_ENV === 'development'`, `DEPLOYMENT_ENV === 'development'`, `LOCAL_DOCKER_FIXED_OTP === 'true'`, `ENABLE_TEST_OTP === 'true'`, and `TEST_OTP_CODE === '123456'`.
   - `generateSecureOtp()` uses that code for both existing and newly registered non-admin accounts in that private development environment, while `verifyOtp()` still validates the stored `bcrypt` challenge hash, expiration, attempt limits, phone binding, and `ADMIN`/`SUPER_ADMIN` OTP block.
   - `staging` and `production` continue to generate random OTPs and reject `123456`.
2. **`D:\careid\docker-compose.integration.yml`**:
   - Bound `postgres`, `backend`, `doctor-web`, and `admin-web` ports strictly to loopback (`127.0.0.1:5433:5432`, `127.0.0.1:3001:3000`, `127.0.0.1:5173:80`, `127.0.0.1:5174:80`) so the fixed-OTP backend is private and not reachable externally.
   - Configured `backend` with `NODE_ENV: development`, `APP_ENV: development`, `DEPLOYMENT_ENV: development`, and `LOCAL_DOCKER_FIXED_OTP: "true"` alongside `ENABLE_TEST_OTP: true` and `TEST_OTP_CODE: 123456`.
3. **`D:\careid\backend\src\modules\auth\tests\doctor-otp-auth.spec.ts`**:
   - Added unit test verifying `123456` is accepted only when `NODE_ENV=development` + `APP_ENV=development` + `DEPLOYMENT_ENV=development` + `LOCAL_DOCKER_FIXED_OTP=true`, and refused when `APP_ENV=staging`.

---

## 2. Backend Build, Tests & Docker Deployment

| Check | Result | Details |
|---|---|---|
| `npx tsc --noEmit` | **PASS** | Exit code `0` |
| `npm run build` | **PASS** | NestJS build succeeded |
| `npx eslint` (changed files) | **PASS** | `auth.service.ts` and `doctor-otp-auth.spec.ts` clean |
| Jest Auth & Vet Suites (`7` suites) | **PASS** | `121/121` tests passed (`auth.service.spec.ts`, `doctor-otp-auth.spec.ts`, `local-patient-otp.spec.ts`, `super-admin-bootstrap.spec.ts`, `pet.service.spec.ts`, `appointment-consultation-booking.spec.ts`, `veterinary-route-registration.spec.ts`) |
| Docker Backend Build & Deploy | **PASS** | `careid-local-integration-backend` rebuilt and recreated (`--no-deps`); PostgreSQL, Doctor Web, Admin Web, and ClamAV preserved intact |
| Health & Readiness (`http://127.0.0.1:3001/api/v1`) | **PASS** | `/health` HTTP `200` (`status: ok`), `/ready` HTTP `200` (`status: ready`, `database: connected`) |

---

## 3. End-to-End Verification Matrix

| Workflow | Status | Verified Evidence |
|---|---|---|
| **Existing Patient App account** | **PASS** | Logged into `+16505557863` on `0025565BN000479` (`com.example.care_id_doctor_app`, `Effective baseUrl=http://127.0.0.1:3001/api/v1`) with OTP `123456`. Loaded `PhaseThreeA Synthetic54928981` (`DOB: 01/01/1990`, `O+`, `ICE Active`), all dashboard/profile APIs returned HTTP `200`. |
| **New Patient App account** | **PASS** | Registered `+12025550188` (`Unified E2E Patient`, `#PT-1797103487561`) through Android `Create Account` UI with OTP `123456`, completed onboarding, logged out, repeat-logged in with `+12025550188` + `123456`, and confirmed the same profile loaded. |
| **Existing Doctor Web account** | **PASS** | Logged into `http://localhost:5173/auth/login` as `Dr. Emily Thorne, DVM` (`+16505555120`) with OTP `123456` (`POST /auth/otp/verify` HTTP `200`). Loaded Veterinary Dashboard, `/veterinary/pets` (`Bella`, `Barnaby`), and `/veterinary/appointments` (`2` appointments) with zero `401` errors; reload restored session and Sign Out redirected cleanly. |
| **Existing Doctor App account** | **BLOCKED** | `CAREID_doctor_app` debug APK built for `http://127.0.0.1:3001/api/v1`, but `adb install -r` failed with `INSTALL_FAILED_UPDATE_INCOMPATIBLE` because the pre-installed `com.careid.doctor` on `0025565BN000479` is release-signed (and uninstalling existing apps was not approved). Backend API OTP `123456` for existing doctors (`+16505555120`, `+918114794703`) returned `HTTP 200`. |
| **New doctor registration** | **NOT TESTED** | Inspected `CAREID_doctor_app/lib/features/auth/doctor_registration_screen.dart` (`/doctors/self-register`, preserves `PENDING` verification until Admin approval); full UI flow not executed. |
| **Admin Panel** | **PASS** | Logged into `http://localhost:5174` (`superadmin@careid.test`), verified `/admin/dashboard`, `/admin/veterinary-doctors` (`30` vets, `5` verified, `25` pending, `30` active), and `/admin/pets -> Veterinary Appointments` (`13` pets, `9` appointments). Noted transient pre-refresh `401`s on initial load and intermittent `500` connection-timeout errors on first dashboard load that succeeded (`200`) on refresh. |
| **Session management** | **PASS** | Physical Android restart restored `PhaseThreeA Synthetic54928981` cleanly; UI `Log Out` returned to `Welcome Back`; API verified `refresh -> 200`, `logout -> 200`, `refreshAfterLogout -> 401`. |
| **Database integrity** | **PASS** | All apps verified against `careid_integration_db` (`127.0.0.1:5433`). Existing doctors (`82`), pets (`13`), appointments (`107`), and `+16505557863` (`1` user, `1` profile `aa2ede22-e198-4283-aa73-dbdfc3e01429`) preserved with zero duplicates; `+12025550188` persisted `1` user and `1` profile (`7fc20714-1fb9-421c-a34c-0bb07f14d52a`). |

---

## 4. Security Regression Results (`http://127.0.0.1:3001/api/v1`)

- Incorrect OTP (`999999`) rejected -> `HTTP 401`
- Valid `123456` challenge verified -> `HTTP 200`
- Challenge replay after verification rejected -> `HTTP 400`
- Token refresh -> `HTTP 200`
- Logout -> `HTTP 200`
- Refresh after logout revoked -> `HTTP 401`
- Loopback-only Docker port bindings (`127.0.0.1:3001`, `5173`, `5174`, `5433`) verified; staging/production fixed-OTP rejection preserved.

---

## 5. Screenshots & Evidence

- `scratch/e2e_u_existing_home.png`: Existing patient `PhaseThreeA Synthetic54928981` logged in via `123456` on `0025565BN000479`
- `scratch/e2e_u_restored.png`: Session restoration after app force-stop/restart
- `scratch/e2e_u_newreg.png`, `scratch/e2e_u_newhome3.png`, `scratch/e2e_u_repeat_home.png`: New patient `+12025550188` (`Unified E2E Patient`) registration, Vault activation, and repeat login via `123456`
- Browser evidence (`0f712f60-53db-42e1-a427-628f178af411`): `final_step_41.png` (Doctor Web & Admin Web verification)
