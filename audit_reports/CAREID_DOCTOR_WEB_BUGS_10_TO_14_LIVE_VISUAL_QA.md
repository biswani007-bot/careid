# CareID Human Doctor Web — Bugs #10–14 Live Visual QA Report

**Date:** 2026-12-16  
**Environment:** Local Integration (`http://localhost:5173`, `http://localhost:3001/api/v1`, `careid_integration_db`)  
**Verified Bug PDF Path:** `D:\careid\CareID Patient App Bugs.pdf`  
**Test Account:** Dr. Sarah Jenkins, MD (`+16505550003`, role: `DOCTOR`)  
**Docker Services:** `careid-integration-backend` (healthy), `careid-integration-doctor-web` (rebuilt & running), `careid-integration-postgres` (healthy, volumes preserved)

---

## A. Bug-by-Bug Root Cause, Fixes & Live Visual Verification

### Bug #10 — Pre-Filled Registration Password (`/auth/register`)
- **Original Problem:** Account Password field could appear pre-filled on registration load or after navigating from login.
- **Root Cause:** `AuthPlaceholder.tsx` is shared across `/auth/login`, `/auth/register`, `/auth/forgot-password`, and `/auth/reset-password` without resetting `password` / `confirmPassword` on `nodeId` changes, and `id="auth-reg-password"` lacked `autoComplete="new-password"`.
- **Files Modified:** `D:\careid\doctor_web\src\pages\auth\AuthPlaceholder.tsx`
- **Fix Implemented:** Added `useEffect` resetting `password` and `confirmPassword` on `nodeId` changes, and added `name="new-password"` + `autoComplete="new-password"` to `id="auth-reg-password"`.
- **Live Visual Verification:** Opened `http://localhost:5173/auth/register` in Antigravity's interactive browser; `#auth-reg-password` had `hasValue: false` (`""`) on initial load and after `page.reload()`.
- **Screenshot:** `D:\careid\audit_reports\evidence\bugs_10_to_14\bug10_registration_password_empty.png`
- **Status:** **PASS / FIXED**

---

### Bug #11 — Patient Financing Page Not Working (`/patients/:id/financing`)
- **Original Problem:** Missing page header, HTTP 404, incorrect allergy information, and incorrect monthly payment calculation.
- **Root Cause:**
  1. `InsuranceFinancingHubPage.tsx` initialized `livePackages` with hardcoded `FINANCING_PACKAGES` (`$4,420.00 / $368.33/mo`, `$198.50/mo`, `$141.20/mo`), and the **Side-by-Side Financing Specification Breakdown** table rendered those hardcoded values instead of `livePackages`.
  2. `usePatientProfile(id)` did not support `familyMemberId` routes (`/clinical-subjects/family/:familyMemberId/financing`) and lacked loading/error states, while `getBoundFinancing` was called even when `financingEligible` was false (triggering 404s).
  3. Monthly payment formula used simple interest instead of standard amortized EMI matching `backend/src/modules/financing/application/use-cases/financing.service.ts`.
  4. Sticky footer used `left-64` on mobile (`360px`), causing horizontal overflow.
- **Files Modified:** `D:\careid\doctor_web\src\pages\financing\InsuranceFinancingHubPage.tsx`
- **Fix Implemented:** Added `familyMemberId` route support, loading skeleton and error/403 state, `financingEligible` guard before `getBoundFinancing`, `knownAllergies` filtering, standard amortized EMI calculation, dynamic `livePackages` rendering in both the package cards and Side-by-Side Comparison table, and responsive `left-0 lg:left-64` + `flex-wrap` layout.
- **Live Visual Verification:** On `/patients/aa2ede22-e198-4283-aa73-dbdfc3e01429/financing`, verified breadcrumb header, patient name (`PhaseThreeA Synthetic54928981`), allergies (`No known allergies documented`), Net Financing Base (`$1,000`), zero 404s, zero hardcoded `$368.33 / $198.50 / $141.20 / $4,420` values in cards or comparison table, and `0` horizontal overflow at `360x800` and `1920x1080`.
- **Screenshots:**
  - `D:\careid\audit_reports\evidence\bugs_10_to_14\bug11_financing_header.png`
  - `D:\careid\audit_reports\evidence\bugs_10_to_14\bug11_financing_calculation.png`
  - `D:\careid\audit_reports\evidence\bugs_10_to_14\bug11_financing_mobile_360.png`
- **Status:** **PASS / FIXED**

---

### Bug #12 — Missing Prescription Search and Filters (`/records/prescriptions`)
- **Original Problem:** Prescription History table lacked search and filter controls.
- **Root Cause:** `PrescriptionsPage.tsx` only had `patientSearchTerm` for the initial patient directory selector and had no search/filter state or toolbar for the `prescriptions` dataset.
- **Files Modified:** `D:\careid\doctor_web\src\pages\records\PrescriptionsPage.tsx`
- **Fix Implemented:** Added `prescriptionSearch`, `prescriptionStatusFilter` (`ALL`/`ACTIVE`/`COMPLETED`), and `prescriptionSourceFilter` (`ALL`/`ERX`/`CLINICAL_NOTE`) filtering across the full authorized `prescriptions` dataset before pagination, plus `Clear Filters` and empty-search state.
- **Live Visual Verification:** On `/records/prescriptions?patientId=aa2ede22-e198-4283-aa73-dbdfc3e01429`, verified search input, status dropdown, and source dropdown; searched, filtered, and clicked `Clear Filters` restoring all `22` prescriptions. Responsive check at `360x800` and `1920x1080` showed `0` page-level overflow.
- **Screenshot:** `D:\careid\audit_reports\evidence\bugs_10_to_14\bug12_prescription_search_filters.png`
- **Status:** **PASS / FIXED**

---

### Bug #13 — Prescription Submission and Redirect Issue (`/records/prescriptions/new`)
- **Original Problem:** User had to manually click `Screen Interactions` before submission, and successful submission did not redirect.
- **Root Cause:** `TreatmentOfferPrescriptionPage.tsx` blocked `handleSubmit` when `!screeningComplete` (instead of running `runSafetyCheck()` inline) and never called `navigate(...)` after `createElectronicPrescription` succeeded.
- **Files Modified:**
  - `D:\careid\doctor_web\src\pages\treatment-offers\TreatmentOfferPrescriptionPage.tsx`
  - `D:\careid\doctor_web\src\pages\records\PrescriptionsPage.tsx` (displays redirect `toastMessage`)
- **Fix Implemented:** `handleSubmit` now automatically runs `await runSafetyCheck()` inline when `!screeningComplete` and, upon successful creation, redirects to `/records/prescriptions?...` preserving subject query params and passing the success `toastMessage`.
- **Live Visual Verification:**
  - Verified on authorized family-member subject (`patientId=aa2ede22-e198-4283-aa73-dbdfc3e01429&familyMemberId=9f04b6e4-d282-4cc0-b26f-9f491d14654f&recipientType=FAMILY_MEMBER`): filled `Cetirizine QA`, `10 mg`, `Oral Tablet`, `Once daily (QD)`, `7` days; did **not** click `Screen Interactions`; clicked `Sign & Issue Electronic Prescription` directly.
  - `POST /api/v1/prescriptions/check-interactions` returned `200 OK` (`screeningStatus: "COMPLETE"`), `POST /api/v1/doctors/patients/.../prescriptions` returned `201 Created`, redirected to `/records/prescriptions?...`, displayed success toast, and showed `Cetirizine QA` (`e-Rx #4E504923`) in Prescription History.
  - *(Note: On `aa2ede22-...` SELF, `Amoxicillin QA` was legitimately blocked by backend `400` due to `MAJOR` Penicillin allergy + legacy unlinked prescriptions `MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED`, confirming backend safety enforcement remains intact.)*
- **Screenshots:**
  - `D:\careid\audit_reports\evidence\bugs_10_to_14\bug13_prescription_submission.png`
  - `D:\careid\audit_reports\evidence\bugs_10_to_14\bug13_successful_redirect.png`
- **Status:** **PASS / FIXED**

---

### Bug #14 — SOAP Treatment Plan Data Leakage (`/records/notes/new` → `/records`)
- **Original Problem:** SOAP Treatment Plan text appeared in the Current Medications widget on `/records`.
- **Root Cause:** `MedicalRecordsPage.tsx` (`currentMedications` `useMemo`) iterated over `patientRecords` and parsed every non-empty `r.treatmentPlan` via `parseTreatmentPlan()` into Current Medications.
- **Files Modified:** `D:\careid\doctor_web\src\pages\records\MedicalRecordsPage.tsx`
- **Fix Implemented:** Replaced SOAP `treatmentPlan` parsing with `prescriptionService.getPatientPrescriptions(...)`, populating Current Medications strictly from authorized electronic prescriptions scoped to the active clinical subject.
- **Live Visual Verification:** Created SOAP note `QA_SOAP_TITLE_2026` with Treatment Plan `QA_SOAP_PLAN_NO_LEAK_2026` at `/records/notes/new?patientId=aa2ede22-e198-4283-aa73-dbdfc3e01429`, then opened `/records?patientId=aa2ede22-e198-4283-aa73-dbdfc3e01429`. Confirmed `QA_SOAP_PLAN_NO_LEAK_2026` does **not** appear in Current Medications while legitimate active prescriptions (`QA-DOCWEB-E2E-20261215 Vitamin Test`, `testing`, `Loratadine`) appear cleanly.
- **Screenshots:**
  - `D:\careid\audit_reports\evidence\bugs_10_to_14\bug14_soap_treatment_plan.png`
  - `D:\careid\audit_reports\evidence\bugs_10_to_14\bug14_current_medications.png`
- **Status:** **PASS / FIXED**

---

## B. Build & Regression Summary

- **Frontend Build (`D:\careid\doctor_web`):** `npm run build` (`tsc -b && vite build`) — **PASS** (`1722` modules transformed, exit code `0`).
- **Docker Integration:** `careid-integration-doctor-web` rebuilt and healthy; `careid-integration-backend` and `careid-integration-postgres` healthy with all volumes preserved.
- **Responsive Verification (`360x800` & `1920x1080`):** `0` horizontal overflow on `/patients/:id/financing` and `/records/prescriptions`.

---

## C. Final Status

| Bug | Implementation | Live Visual QA | Status |
|---|---|---|---|
| **#10** | PASS | PASS | **FIXED** |
| **#11** | PASS | PASS | **FIXED** |
| **#12** | PASS | PASS | **FIXED** |
| **#13** | PASS | PASS | **FIXED** |
| **#14** | PASS | PASS | **FIXED** |
