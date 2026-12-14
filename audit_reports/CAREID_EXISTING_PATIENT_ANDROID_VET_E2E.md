# CareID — Physical Android Veterinary End-to-End Test Report

**Date:** 2026-12-13  
**Project Root:** `D:\careid`  
**Execution Mode:** Real Physical Android + Existing `careid-local-integration` Docker + Real PostgreSQL (`careid_integration_db`)  
**Authentication Modification:** None (existing localhost OTP `123456` preserved unchanged)

---

## 1. Environment

| Component | Observed Configuration / Status |
|---|---|
| **Docker Stack (`careid-local-integration`)** | All 5 containers `Up (healthy)`: `careid-integration-backend` (`127.0.0.1:3001->3000/tcp`), `careid-integration-doctor-web` (`5173->80/tcp`), `careid-integration-admin-web` (`5174->80/tcp`), `careid-integration-postgres` (`5433->5432/tcp`), `careid-integration-clamav` |
| **Backend Health & Version** | `http://127.0.0.1:3001/api/v1` — `/health` HTTP `200` (`status: ok`), `/ready` HTTP `200` (`status: ready`, `database: connected`), image `careid-local-integration-backend:latest` |
| **Database Identity** | `careid_integration_db` on `127.0.0.1:5433` (baseline: `users=873`, `patient_profiles=690`, `doctor_profiles=82`, `pets=13`, `appointments=107`, `pet_clinical_records=1`) |
| **Physical Android Device** | `0025565BN000479` (`product:GalaxianIND`, `model:A001T`) |
| **Patient App (`com.example.care_id_doctor_app`)** | Debug APK configured for `[ApiConstants] Effective baseUrl=http://127.0.0.1:3001/api/v1 (isUsingLocalBackend=true)` over `adb reverse tcp:3001 tcp:3001` |

---

## 2. E2E Workflow Results

| Phase | Status | Verified Details |
|---|---|---|
| **1. Environment Verification** | **PASS** | All 5 Docker containers healthy; `:3001`, `:5173`, `:5174`, `:5433` responsive; production untouched. |
| **2. Existing Patient Android Login** | **PASS** | Logged out previous test session via UI (`Profile -> Log Out`), signed in as existing synthetic patient `+16505557863` using OTP `123456`. `PhaseThreeA Synthetic54928981` (`aa2ede22-e198-4283-aa73-dbdfc3e01429`, `DOB: 01/01/1990`, `O+`, `ICE Active`) loaded with all dashboard APIs returning HTTP `200`. |
| **3. Pet Registration** | **PASS** | Navigated `Home -> Health Records -> Pets -> Register Pet`. Verified empty-name validation (`"Please enter your pet's name"`), submitted **`Luna Vet E2E`** (`Canine (Dog)`, `Golden Retriever`, `MALE`, `24.5 kg`, `"Fictional E2E vet companion"`). `POST /api/v1/pets` returned HTTP `201`; `pets` row persisted (`id: 04de6a65-63a3-4d52-b348-d23140db6ead`, `owner_user_id: 192239e8-c2cc-4fa6-bd56-818eec7ab6da`). App restart confirmed `Luna Vet E2E` persisted (`COMPANIONS ON FILE: 02`). |
| **4. Veterinary Doctor Discovery** | **PASS** | Tapped `Book Consultancy` on `Luna Vet E2E`, searched `"Biswann"`, and selected verified active veterinarian **`Dr. Biswann Prhan`** (`4725e252-ff09-43ce-84dc-655cb05c872f`, `Veterinary Medicine`, `Care ID Verified • Veterinary Specialist`). |
| **5. Veterinary Appointment Booking** | **PASS** | Generated future slots via `Dr. Biswann Prhan`'s authorized schedule endpoint (`POST /schedules/0e1452f9-a179-44d5-9597-4b9c006ac40b/generate-slots` -> `200`, `36` slots for `2026-12-14`..`16` because prior `2026-12-12` slots were past-dated). Selected `Mon, Dec 14, 2026` `09:00 AM` (`test • 30 min`), reviewed `Luna Vet E2E (DOG)` + `Dr. Biswann Prhan`, and confirmed booking (`POST /api/v1/appointments` -> HTTP `201`). Persisted row: `id: f232c8f9-0c9b-4265-bc04-6af54a5bc01e`, `appointment_number: APT-20261212-1C56FD`, `slot_id: 8f6d7a6c-dfd1-42f5-b61f-68bbb02ae069` (`slot_status: BOOKED`), `status: SCHEDULED`. |
| **6. Doctor Web Verification** | **PASS** | Logged into `http://localhost:5173` as `Dr. Biswann Prhan` (`+918114794703`, OTP `123456`). Verified `APT-20261212-1C56FD` (`Luna Vet E2E`, `PhaseThreeA Synthetic54928981`, `2026-12-14 09:00-09:30`, `Scheduled`) on `/veterinary/appointments` (HTTP `200`) and persistence after reload. Opened `Luna Vet E2E`'s chart (no human/unrelated records) and created 1 clinical encounter (`POST /doctors/pets/04de6a65-63a3-4d52-b348-d23140db6ead/records` -> HTTP `201`, `Annual Vet Wellness E2E`, `24.5 kg`, `38.6 C`), verified persisted after reload with Clinician `Dr. Biswann Prhan` (`pet_clinical_records.id: f247983e-ef4d-4059-b765-f35616adb44e`). |
| **7. Admin Panel Verification** | **PASS** | Verified on `http://localhost:5174` (`superadmin@careid.test`): `Dr. Biswann Prhan` is `ACTIVE` and `VERIFIED` (`/admin/veterinary-doctors`), `Luna Vet E2E` (`24.5 kg`, `1 Booked`) appears in Pet Vault Companion Directory, and `APT-20261212-1C56FD` (`SCHEDULED`) appears in Pet Vault Veterinary Appointments. |
| **8. Patient App Synchronization** | **PASS** | Force-stopped and restarted Patient App on `0025565BN000479`; session restored cleanly to `PhaseThreeA Synthetic54928981`, and `Home -> Upcoming` displayed `DEC 14 • Scheduled • Veterinary Medicine Visit • Dr. Biswann Prhan • 09:00 AM`. |
| **9. Security Regression** | **PASS** | Verified non-destructively on `:3001`: owner `GET /pets/:id` -> `200`; unrelated patient `GET /pets/:id` -> `403`, `GET /appointments/:id` -> `403`; assigned vet `Dr. Biswann Prhan` `GET /doctors/pets/:id` & `/records` -> `200`; unassigned vet `Dr. Emily Thorne, DVM` `GET /doctors/pets/:id` & `/records` -> `403`; `luna_pet_count = 1`, `luna_apt_count = 1`. |

---

## 3. Evidence Summary

- **Patient App Logcat (`http://127.0.0.1:3001/api/v1`):**
  - `POST /auth/otp/request -> HTTP 200`
  - `POST /auth/otp/verify -> HTTP 200`
  - `GET /patients/me/full -> HTTP 200`, `GET /patients/me/dashboard -> HTTP 200`
  - `POST /pets -> HTTP 201`, `GET /pets -> HTTP 200`
  - `GET /doctors/categories -> HTTP 200`, `GET /doctors -> HTTP 200`
  - `GET /doctors/4725e252-ff09-43ce-84dc-655cb05c872f/consultation-services -> HTTP 200`
  - `GET /schedules/doctor/4725e252-ff09-43ce-84dc-655cb05c872f/availability -> HTTP 200`
  - `POST /appointments -> HTTP 201`
  - `GET /appointments/f232c8f9-0c9b-4265-bc04-6af54a5bc01e -> HTTP 200`
- **Screenshots:**
  - Android: `scratch/e2e_v_existing_home2.png`, `scratch/e2e_v_addpet_val.png`, `scratch/e2e_v_pet_filled.png`, `scratch/e2e_v_pet_saved.png`, `scratch/e2e_v_biswann.png`, `scratch/e2e_v_slots_list.png`, `scratch/e2e_v_review.png`, `scratch/e2e_v_booked.png`, `scratch/e2e_v_sync_upcoming.png`
  - Browser (`2f3efc84-e76f-40e9-b3e5-5081751fdd92`): `final_step_39.png`

---

## 4. Final Acceptance

All **10 Final Acceptance Criteria** passed end-to-end across physical Android (`0025565BN000479`), Doctor Web (`:5173`), Admin Web (`:5174`), NestJS Backend (`:3001`), and PostgreSQL (`careid_integration_db`).
