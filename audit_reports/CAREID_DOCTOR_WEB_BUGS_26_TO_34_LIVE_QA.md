# CareID Doctor Web — Bugs #26–34 Live QA Report

**Date:** 2026-12-16  
**Environment:** Local Integration (`http://localhost:5173`, Backend `http://localhost:3001/api/v1`, DB `careid_integration_db`)  
**Human Doctor Session:** Dr. Sarah Jenkins, MD (`+1 6505550003`, OTP `123456`)  
**Veterinary Doctor Session:** Dr. Biswann Prhan (`+91 8114794703`, OTP `123456`)  

---

## 1. Bug-by-Bug Root Cause, Modified Files & Status

| Bug | Status | Root Cause & Fix | Modified File(s) |
|---|---|---|---|
| **#26 — Raw Enum Values Displayed** | **PASS** | Patient directory, profile, vitals, medical history, and financing hubs rendered raw enums (`O_POSITIVE`, `B_POSITIVE`, `MALE`, `OTHER`). Created shared [enumFormatters.ts](file:///D:/careid/doctor_web/src/utils/enumFormatters.ts) (`formatBloodGroup`, `formatGender`, `formatPaymentPreference`) and applied it across demographic/patient pages without altering DB/API values. | [enumFormatters.ts](file:///D:/careid/doctor_web/src/utils/enumFormatters.ts), [PatientDirectoryPage.tsx](file:///D:/careid/doctor_web/src/pages/patients/PatientDirectoryPage.tsx), [PatientProfilePage.tsx](file:///D:/careid/doctor_web/src/pages/patients/PatientProfilePage.tsx), [PatientMedicalHistoryPage.tsx](file:///D:/careid/doctor_web/src/pages/patients/PatientMedicalHistoryPage.tsx), [PatientVitalsDiagnosticsPage.tsx](file:///D:/careid/doctor_web/src/pages/patients/PatientVitalsDiagnosticsPage.tsx), [MedicalRecordsPage.tsx](file:///D:/careid/doctor_web/src/pages/records/MedicalRecordsPage.tsx), [InsuranceFinancingHubPage.tsx](file:///D:/careid/doctor_web/src/pages/financing/InsuranceFinancingHubPage.tsx) |
| **#27 — Duplicate Units & Patient ID** | **PASS** | `PatientProfilePage.tsx` rendered `#{patient.patientNumber}` even when `patientNumber === phone`, and vitals cards could append `mmHg` twice when `bp` already included units. Applied `formatBloodPressureValue()` and guarded `patient.patientNumber !== patient.phone` on profile and records headers. | [PatientProfilePage.tsx](file:///D:/careid/doctor_web/src/pages/patients/PatientProfilePage.tsx), [MedicalRecordsPage.tsx](file:///D:/careid/doctor_web/src/pages/records/MedicalRecordsPage.tsx) |
| **#28 — Incorrect Breadcrumb Labels** | **PASS** | `/patients/new`, `/records/prescriptions/new`, and `/cash-discount-requests` lacked explicit contextual mappings in `Breadcrumbs.tsx`. Added `Dashboard → Patients → New Patient`, `Dashboard → Patients → Prescriptions → New Prescription`, and `Dashboard → Cash Discount Requests`. | [Breadcrumbs.tsx](file:///D:/careid/doctor_web/src/components/layout/Breadcrumbs.tsx) |
| **#29 — Security Settings Badge Clipping (`/settings/ehr`)** | **PASS** | Decorative `w-24 h-24` corner circles in `EhrIntegrationPage.tsx` lacked `z-0`, and badge containers lacked `relative z-10 flex-wrap`. Added `z-0` to decorative shapes and `relative z-10 flex-wrap` to card headers/badges (`OPERATIONAL`, `BLOCKED_EXTERNAL_DEPENDENCY`). | [EhrIntegrationPage.tsx](file:///D:/careid/doctor_web/src/pages/settings/EhrIntegrationPage.tsx) |
| **#30 — Veterinary Pet Search Requires Enter (`/veterinary/pets`)** | **PASS** | `VeterinaryPetPage.tsx` only updated `submittedSearch` inside `onKeyDown` (`Enter`). Added a 250ms debounced `useEffect` on `search` (with immediate clear when empty) and stale-request guard (`active`). | [VeterinaryPetPage.tsx](file:///D:/careid/doctor_web/src/pages/pets/VeterinaryPetPage.tsx) |
| **#31 — Veterinary Sidebar Highlight (`?tab=vault`)** | **PASS** | `VeterinaryLayout.tsx` used a faint `bg-[#3f1d8b]/15 text-[#3f1d8b]` style for `Medical Records` (`isVaultActive`) instead of the active dark-purple highlight (`bg-[#3f1d8b] text-[#ab8efd] font-semibold`). Updated `isVaultActive` styling and verified persistence across click and browser reload. | [VeterinaryLayout.tsx](file:///D:/careid/doctor_web/src/components/layout/VeterinaryLayout.tsx) |
| **#32 — Incorrect Veterinary Encounter Temperature** | **PASS** | Encounter `2cf96510-0e44-48d4-981f-cccb6e08758c` (`Luna Vet E2E`, `test`) stored `temperature_c = 96` (a Fahrenheit reading), and `VeterinaryPetPage.tsx` blindly appended `°C`. Added `formatVeterinaryTemperature()` (85–115 -> `°F`, 30–45 -> `°C`, otherwise `unit unverified`) without modifying the DB value. Verified `Temp: 96 °F` alongside `Temp: 38.6 °C`. | [VeterinaryPetPage.tsx](file:///D:/careid/doctor_web/src/pages/pets/VeterinaryPetPage.tsx) |
| **#33 — Missing Veterinary Appointment Filters (`/veterinary/appointments`)** | **PASS** | `VeterinaryAppointmentsPage.tsx` rendered an unfiltered list. Added status tabs (`All`, `Scheduled`, `Confirmed`, `In Progress`, `Completed`, `Cancelled`) with live count badges, search input (`Search pet, guardian, reason...`), and empty/clear-filter states. | [VeterinaryAppointmentsPage.tsx](file:///D:/careid/doctor_web/src/pages/veterinary/VeterinaryAppointmentsPage.tsx) |
| **#34 — Nested Main Landmarks (`/records`)** | **PASS** | `PatientLayout.tsx` already renders `<main id="main-content">`, and `MedicalRecordsPage.tsx` rendered an inner `<main>` for the timeline. Replaced the inner `<main>` with `<div role="region" aria-label="Chronological Records Timeline">`. Verified `main` count = `1` and `nestedMainCount = 0`. | [MedicalRecordsPage.tsx](file:///D:/careid/doctor_web/src/pages/records/MedicalRecordsPage.tsx) |

---

## 2. Build & Container Verification

- `npm run build` (`tsc -b && vite build`) in `D:\careid\doctor_web`: **PASS** (exit code `0`, 1723 modules transformed).
- `docker compose -f docker-compose.integration.yml up -d --build doctor-web`: **PASS** (`careid-integration-doctor-web` Running, `careid-integration-backend` Healthy, `careid-integration-postgres` Healthy; zero DB records modified or deleted).

---

## 3. Live Browser & Cross-Module Regression Results

- **Human Doctor Web (`6505550003`):**
  - **#26:** `/patients` (`36 yrs / Male`, `34 yrs / Other`), `/patients/aa2ede22-...` (`O+`, `36 • M • Jan 1, 1990`), `/cash-discount-requests` (`Full Payment`, `Financing`) — **PASS**.
  - **#27:** BP shows `—` / `Unavailable` (no `mmHg mmHg`); Patient header shows `+16505557863` / `HV-ID: VHP-8924-54928` without duplicate phone — **PASS**.
  - **#28:** `/patients/new` (`Dashboard > Patients > New Patient`, `Patients` link navigates cleanly), `/records/prescriptions/new` (`Dashboard > Patients > Prescriptions > New Prescription`), `/cash-discount-requests` (`Dashboard > Cash Discount Requests`) — **PASS**.
  - **#29:** `/settings/ehr` badges (`OPERATIONAL`, `BLOCKED_EXTERNAL_DEPENDENCY`) fully visible above decorative circles at `360px`, `768px`, `1280px` — **PASS**.
  - **#34:** `/records` has `mainTagCount: 1`, `mainRoleCount: 1`, `nestedMainCount: 0`; tabs `All Records | Medical | Dental | Vision` and `Change Patient` intact — **PASS**.
- **Veterinary Doctor Web (`+91 8114794703`, Dr. Biswann Prhan):**
  - **#30:** Typing `Lu` on `/veterinary/pets` without Enter filtered 3 pets (`Luna Vet E2E`, `Test`, `Rrrr`) -> `Luna Vet E2E`; clearing restored all 3 — **PASS**.
  - **#31:** `Medical Records` (`/veterinary/pets?tab=vault`) has `aria-current="page"` and `bg-[#3f1d8b] text-[#ab8efd]`, persisting across reload — **PASS**.
  - **#32:** `Luna Vet E2E` (`04de6a65-...`) encounter `test` displays `Temp: 96 °F`, while `38.6` encounters display `Temp: 38.6 °C` — **PASS**.
  - **#33:** `/veterinary/appointments` displays `All (5)`, `Scheduled (3)`, `Confirmed (0)`, `In Progress (0)`, `Completed (2)`, `Cancelled (0)`, live tab filtering, search (`Luna`, `Test`, `zzzNoMatch999`), and `Clear filters` — **PASS**.

---

## 4. Responsive QA (`360px`, `393px`, `412px`, `768px`, `1280px`, `1920px`)

- **Human (`/settings/ehr`, `/records`):** Zero horizontal overflow (`overflowItems: []`) across all 6 viewports — **PASS**.
- **Veterinary (`/veterinary/appointments`, `/veterinary/pets`):** Zero horizontal overflow (`bodyWidth` matches viewport width) across all 6 viewports — **PASS**.

---

## 5. Screenshot Evidence (`D:\careid\audit_reports\evidence\bugs_26_to_34\`)

- `01_after_bug26_patients_list.png`, `02_after_bug26_patient_profile_enums.png`, `03_after_bug26_cash_discount_enums.png`
- `04_after_bug27_patient_id.png`, `05_after_bug27_records_vitals.png`
- `06_after_bug28_new_patient.png`, `07_after_bug28_new_rx.png`, `08_after_bug28_cash_discount.png`
- `09_after_bug29_ehr_badges_1280px.png`, `10_after_bug29_ehr_badges_360px.png`
- `11_after_bug34_single_main.png`
- `12_after_bug30_pet_search_filtered.png`, `13_after_bug30_pet_search_restored.png`
- `14_after_bug31_vault_highlight.png`
- `15_after_bug32_vet_temp.png`
- `16_after_bug33_vet_appointments.png`
- `17_after_vet_responsive_360px.png`, `18_after_vet_responsive_1280px.png`

---

## 6. Remaining Issues (Minor / Pre-existing)

1. `/patients` `Recently Viewed` sidebar widget still shows cached `mrn • phone` pairs when `mrn` was previously stored as phone.
2. `/cash-discount-requests` audit trail narrative string from backend logs still contains `FULL_PAYMENT` in the raw server-authored sentence.
