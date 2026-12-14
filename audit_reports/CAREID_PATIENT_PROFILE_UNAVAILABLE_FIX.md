# CareID — Patient App Profile Unavailable & Data Loading Verification Report

**Date:** 2026-12-13  
**Environment:** Local Docker Integration (`careid-local-integration`, `http://127.0.0.1:3001/api/v1`) + Physical Android Device (`0025565BN000479`)

---

## 1. Exact Root Cause
- **Root Cause:** `Profile Unavailable`, `DOB: Unavailable`, `Blood Group: Unavailable`, and `Tap to retry profile sync` on `HomePage` occur **only when the local `adb reverse tcp:3001 tcp:3001` tunnel is missing** (causing `GET /api/v1/patients/me/full` and `/patients/me/dashboard` to fail with `SocketException: Connection refused`, leaving `DemoPatientProfileStore.currentProfile.fullName` empty and `lastError != null`).
- **Networking Regression Check:** The recent `maxTransientRetries = 1` and `USE_LOCAL_BACKEND` changes in `CAREID_patient_app/lib/core/network/api_client.dart` and `api_constants.dart` did **not** break profile loading: with `adb reverse tcp:3001 tcp:3001` active, `HomePage` loaded `PhaseThreeA Synthetic54928981`, `01/01/1990`, and `O+` immediately (`GET /patients/me/full -> HTTP 200 (10ms)`, `GET /patients/me/dashboard -> HTTP 200 (73ms)`).
- No Patient App code changes or APK rebuilds were required.

## 2. Failing Endpoint (When ADB Reverse Missing) & Live API Response
- **Endpoints:** `GET http://127.0.0.1:3001/api/v1/patients/me`, `GET /api/v1/patients/me/full`, `GET /api/v1/patients/me/dashboard`
- **Before (without `adb reverse`):** Client `SocketException` (`Connection refused`), status `0` -> `Profile Unavailable` / `Tap to retry profile sync`.
- **After (with `adb reverse tcp:3001 tcp:3001`):**
  - `GET /api/v1/patients/me` -> `HTTP 200`:
    - `id`: `aa2ede22-e198-4283-aa73-dbdfc3e01429`
    - `firstName`: `PhaseThreeA`, `lastName`: `Synthetic54928981`
    - `phone`: `+16505557863`
    - `dateOfBirth`: `1990-01-01`
    - `bloodGroup`: `O_POSITIVE`
  - Device logcat (`task-69180`):
    - `[ApiConstants] Effective baseUrl=http://127.0.0.1:3001/api/v1 (isUsingLocalBackend=true)`
    - `[ApiClient] GET http://127.0.0.1:3001/api/v1/patients/me/full -> HTTP 200 (10ms)`
    - `[ApiClient] GET http://127.0.0.1:3001/api/v1/patients/me/dashboard -> HTTP 200 (73ms)`
    - `[ApiClient] GET http://127.0.0.1:3001/api/v1/health-cards -> HTTP 200 (308ms)`
    - `[ApiClient] GET http://127.0.0.1:3001/api/v1/qr/me -> HTTP 200 (404ms)`
    - `[ApiClient] GET http://127.0.0.1:3001/api/v1/appointments -> HTTP 200 (420ms)`

## 3. Files Changed
- **None** for this regression check (existing `CAREID_patient_app` code verified working as-is when `adb reverse tcp:3001 tcp:3001` is active).

## 4. Tests Executed (Existing Verified Suites)
- Previously executed in this session after the latest Patient App and Doctor App edits:
  - `CAREID_patient_app`: `8/8` tests passed (`api_constants_test.dart`, `pet_records_page_test.dart`, `pet_profile_page_test.dart`, `subject_isolation_test.dart`).
  - `CAREID_doctor_app`: `10/10` tests passed (`api_constants_and_error_state_test.dart`, `vet_treatment_offers_isolation_test.dart`, `veterinary_models_and_records_test.dart`).

## 5. Physical Android Screenshots
- `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\p0_prof_repro.png` (Home Digital Health ID loaded: `PhaseThreeA Synthetic54928981`, `01/01/1990`, `O+`, `ICE Active`).

## 6. Patient App Screen-by-Screen Results (`0025565BN000479`)
| Screen | Result | Observed Data |
|---|---|---|
| Home / Digital Health ID | **PASS** | `PhaseThreeA Synthetic54928981`, `01/01/1990`, `O+`, `ICE Active`, `Member since Dec 2026` |
| Profile | **PASS** | `PhaseThreeA Synthetic54928981`, `PT-1796362434908`, `Card: Active`, `Records: 36`, `VHP-8924-54928 • VALOR HEALTH PLAN` |
| Medical | **PASS** | `37 Total Records`, `Status: Live` |
| Dental | **PASS** | `7 Total Records`, `Status: Live` |
| Vision | **PASS** | `2 Total Records`, `Status: Live` |
| Pets | **PASS** | `02` companions (`Luna Vet E2E`, `Phase9 Barnaby`) |
| Pet Profile (`Luna Vet E2E`) | **PASS** | `Dog • Golden Retriever`, `Sex: Male`, `Medical` / `Dental` / `Vision` tabs |
| App Restart Persistence | **PASS** | `am force-stop` + relaunch restored `PhaseThreeA Synthetic54928981` cleanly |

## 7. Doctor App Regression (`0025565BN000479`)
- **Veterinary Dashboard:** **PASS** — `Dr. Biswann Prhan`, `PET APPOINTMENTS: 4`, `PET PATIENTS: 3`, `Find Pet Patient`, `Pet Owner Messages`, `Pet Queue`, zero Treatment Offer workflows.
- **Pet Patients & Pet Visits:** **PASS** — `Luna Vet E2E (DOG)` visible in both screens.

## 8. Remaining Issues
- Ensure `D:\careid\start_local_android_dev.ps1 -Watch` is running whenever testing on physical Android over USB so `adb reverse tcp:3001 tcp:3001` is not lost between ADB restarts.
