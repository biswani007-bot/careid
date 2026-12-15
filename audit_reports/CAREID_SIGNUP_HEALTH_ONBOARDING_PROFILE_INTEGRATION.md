# CareID Patient App — Signup, Health Information Onboarding & Profile Integration Report

**Date:** 2026-12-14  
**Environment:** Local Docker `careid-local-integration` (`http://127.0.0.1:3001/api/v1`, PostgreSQL `careid_integration_db`), Android device `0025565BN000479`

---

## 1. Phase 1 Audit Summary
- **Signup (`create_account_page.dart`):** Missing `Date of Birth`, `Gender`, and `Address`. `email` was passed to `mobile_number_page.dart` via route arguments.
- **Health Info Onboarding (`health_info_page.dart`):** Contained hardcoded fake clinical defaults (`O+`, `175` cm, `70` kg, `High Blood Pressure`, `Penicillin (Mild rash)`, `Atorvastatin 20mg`, `Diabetes`), and "Add" buttons appended hardcoded mocks (`Latex (Skin redness)`, `Metformin 500mg`, `Appendectomy (2018)`). Edit Medication was an empty callback `() {}`. Did not load existing backend records and silently swallowed save errors.
- **Backend (`PatientProfile` in `schema.prisma`):** Already had `dateOfBirth`, `gender`, `bloodGroup`, `currentAddress*`, `knownAllergies`, `chronicConditions`, `disabilities`. Missing `heightCm`, `weightKg`, `currentMedications`, `previousSurgeries`, and `familyHealthHistory`.
- **Patient-facing wording:** 23 Dart files contained `Health Vault`, `Care ID Vault`, or `CareID Vault` copy.

---

## 2. Changes Implemented

### Backend (`D:\careid\backend`)
- **Additive SQL migration:** `prisma/migrations/20261214200000_patient_onboarding_health_fields/migration.sql` (applied cleanly to `careid_integration_db`, zero existing data modified):
  - `height_cm DOUBLE PRECISION`
  - `weight_kg DOUBLE PRECISION`
  - `current_medications JSONB NOT NULL DEFAULT '[]'::jsonb`
  - `previous_surgeries JSONB NOT NULL DEFAULT '[]'::jsonb`
  - `family_health_history TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[]`
- Updated `prisma/schema.prisma`, regenerated Prisma Client (`npx prisma generate`).
- Updated `update-medical-summary.dto.ts`, `full-patient-profile.dto.ts`, and `patient.service.ts` (`updateMedicalSummary` + `getFullProfile`) so all 5 fields validate, persist to PostgreSQL, and reload cleanly on `GET /api/v1/patients/me/full`.
- **Doctor-authored records & prescriptions remain completely isolated and untouched.**

### Patient App (`D:\careid\CAREID_patient_app`)
- **Signup (`create_account_page.dart`):**
  - Added `Date of Birth` date picker (prevents future dates, formats `YYYY-MM-DD` without timezone day shift).
  - Added `Gender` selector mapped to backend enum (`MALE`, `FEMALE`, `OTHER`, `PREFER_NOT_TO_SAY`).
  - Added `Address` section (`Address line`, `City`, `State`, `Postal code`, `Country`).
  - Passes all fields to `mobile_number_page.dart`.
- **Post-OTP Persistence (`mobile_number_page.dart`):**
  - Persists `firstName`, `lastName`, `dateOfBirth`, `gender` via `PATCH /patients/me/basic`, `email`/`phone` via `PATCH /patients/me/contact`, and `currentAddress` via `PATCH /patients/me/address`, then reloads `DemoPatientProfileStore.instance.loadFromBackend()`.
- **Health Information Onboarding (`health_info_page.dart`):**
  - Removed all hardcoded fake clinical defaults and mock "Add" values.
  - Loads persisted values from `GET /api/v1/patients/me/full` on open.
  - Added real dialogs for Add Allergy (with category, allergen, reaction; mutually exclusive with `No known allergies`), Add/Edit Medication (name, strength, dosage, frequency, timing; mutually exclusive with `_noMedications`), and Add Procedure (name, optional year; mutually exclusive with `_noSurgeries`).
  - Added height (`cm` ↔ `ft & in`) and weight (`kg` ↔ `lb`) conversion to metric on save.
  - Persists all 6 sections to `PATCH /patients/me/medical-summary` with real error handling (removed silent `catch (_) {}`).
- **Health Vault → CareID Text Replacement:** Replaced patient-facing `Health Vault` / `Care ID Vault` / `CareID Vault` strings with `CareID` across 23 Flutter files (leaving internal class names, routes, storage keys, and backend contracts unchanged).
- **SOS Preservation:** Emergency Center SOS countdown, dialer handoff, Emergency Contacts CRUD, and Country Code Selector remain untouched and passing.

---

## 3. Verification Matrix

| Check | Status | Evidence |
|---|---|---|
| Backend additive migration applied to `careid_integration_db` | **PASS** | `ALTER TABLE` succeeded; zero existing data modified |
| Docker backend rebuild & restart (`--no-deps backend`) | **PASS** | `careid-integration-backend` rebuilt and started healthy |
| Live API bug caught & fixed (`currentMedications` / `previousSurgeries`) | **PASS** | Untyped `Record<string, any>[]` caused `class-transformer` to strip items into `[[]]`; fixed with typed `@ValidateNested({ each: true })` DTOs (`PatientMedicationItemDto`, `PatientSurgeryItemDto`) and plain-object mapping in `patient.service.ts` |
| Backend `npm run build` | **PASS** | Exited 0 |
| Backend Jest unit tests (`health-onboarding`, `emergency-contacts`, `nearby-hospitals`) | **PASS** | **16/16 PASS** |
| Live API `GET /patients/me/full` exposes all 5 new fields | **PASS** | `heightCm`, `weightKg`, `currentMedications`, `previousSurgeries`, `familyHealthHistory` |
| Live API `PATCH /patients/me/basic` (DOB, gender) + reload | **PASS** | `200`, verified `1992-08-15`, `OTHER` |
| Live API `PATCH /patients/me/contact` (email) + reload | **PASS** | `200`, verified `onboarding.verify@careid.test` |
| Live API `PATCH /patients/me/address` + reload | **PASS** | `200`, verified `100 Synthetic Way, Austin, TX 78701, USA` |
| Live API `PATCH /patients/me/medical-summary` (all health fields) + reload | **PASS** | `200`, verified `heightCm: 172.5`, `weightKg: 68.2`, `knownAllergies`, `chronicConditions`, `currentMedications`, `previousSurgeries`, `familyHealthHistory` (original synthetic state restored cleanly) |
| Flutter `flutter analyze` (modified signup/health files) | **PASS** | `No issues found!` |
| Flutter `signup_and_health_info_test.dart` | **PASS** | **2/2 PASS** |
| Flutter Emergency Center regression tests | **PASS** | **33/33 PASS** (total **35/35**) |
| Physical Android APK build & install (`adb install -r`) | **PASS** | `Success` on `0025565BN000479` (app data preserved) |
| Physical Android `Create Account` UI screenshot | **PASS** | `scratch/verify_home.png` shows DOB, Gender, Address fields cleanly rendered with zero overflow |
| Physical Android full interactive signup submission & restart reload | **NOT VERIFIED** | Device was already on `Create Account`; did not submit or overwrite user flow |

---

## 4. Remaining Notes
- To expose the 5 newly added `PatientProfile` columns through the running Docker container on `http://127.0.0.1:3001/api/v1`, rebuild/restart `careid-integration-backend` (`docker compose -f D:\careid\docker-compose.integration.yml up -d --build backend`).
- Pre-existing `Ahem` monospace test font overflows on section headers in `CreateAccountPage` and `HealthInfoPage` at `393px` in widget tests; tests verified at `600x900` viewport.
