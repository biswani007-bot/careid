# CareID Doctor Web — Simplified Prescription Workflow & Ownership Investigation Report

**Date:** 2026-12-16  
**Environment:** Local Integration (`http://localhost:5173`, Backend `http://localhost:3001/api/v1`, DB `careid_integration_db`)  
**Authenticated Clinician:** Dr. Sarah Jenkins, MD (`Metro General Hospital`, `+16505550003`)  

---

## 1. Root Cause of Ownership Error

When issuing an `ACTIVE` prescription for `SELF` patient `PhaseThreeA Synthetic54928981` (`aa2ede22-e198-4283-aa73-dbdfc3e01429`), the backend returned:
> `Cannot issue active prescription: ... patient has prior prescriptions with unverified subject ownership or content. You may save as a draft until resolved.`

### Investigation Findings
1. **Backend Ownership Logic (`D:\careid\backend\src\modules\prescription\prescription.repository.ts`, `getSubjectCurrentMedications()`, lines 285–312):**
   - Queries `prescriptions` where `{ patientProfileId, familyMemberId, status: { in: ['ACTIVE', 'VERIFIED'] } }`.
   - For `SELF` (`familyMemberId === null`), line 304 checks:
     `(!familyMemberId && !verifiedEncounter && !verifiedAppointment)`
   - If a `SELF` prescription has **neither** a verified `encounterId` (linked to a non-deleted `MedicalRecord` with matching `patientProfileId` and `familyMemberId: null`) **nor** a verified `appointmentId` (linked to a non-deleted `SELF` human `Appointment` with matching `patientProfileId`), `getSubjectCurrentMedications()` sets `ambiguous = true`, which adds `MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED` in `getSubjectScreeningData()`.
   - This rule is intentional and enforced by unit test `subject-screening.spec.ts` ("does not use unverified historical SELF medications as current subject data", lines 98–104), preventing legacy/unlinked prescriptions (whose `family_member_id IS NULL` could represent an unscoped dependent) from being silently treated as verified `SELF` clinical history.
2. **Database Audit (`prescriptions` for `aa2ede22-e198-4283-aa73-dbdfc3e01429`):**
   - Out of **10** `ACTIVE` `SELF` (`family_member_id IS NULL`) prescriptions for `aa2ede22-e198-4283-aa73-dbdfc3e01429`, **9** have valid `appointment_id` (and/or `encounter_id`) links to `SELF`.
   - **Exactly 1 record** has `family_member_id IS NULL`, `appointment_id IS NULL`, and `encounter_id IS NULL`, triggering `MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED`:

| Prescription ID | Title | Drug Item | Status | `family_member_id` | `appointment_id` | `encounter_id` | `doctor_id` | Created At |
|---|---|---|---|---|---|---|---|---|
| `01cf173f-0954-403a-abf9-75f051c34979` | `Prescription for Z00.00 Synthetic QA Test` | `QA-DOCWEB-E2E-20261215 Vitamin Test` | `ACTIVE` | `NULL` | `NULL` | `NULL` | `771bee09-3092-4599-9e76-fc31f97f7d05` | `2026-12-15 08:21:42.702` |

3. **Conclusion:**
   - The ownership query is **working as designed**—it did not leak or include other clinical subjects' prescriptions.
   - Record `01cf173f-0954-403a-abf9-75f051c34979` was not deleted or reassigned; the backend restriction is preserved and this exact record is flagged for authorized administrative/clinical reconciliation (or synthetic QA retirement via `retireSyntheticTestPrescription`).

---

## 2. Changed Files (Across This Workflow Simplification)

| File | Summary |
|---|---|
| [NewMedicationOrderModal.tsx](file:///D:/careid/doctor_web/src/components/shared/NewMedicationOrderModal.tsx) | Removed `RX-09 Clinical Safety Screening` panel, `Run Safety Screening` button, and manual pre-submission screening state; preserved patient identity card, allergy banner, form validation, confirmation checkbox, `Save Draft`, `Cancel`, and `Confirm & Issue Prescription`. |
| [TreatmentOfferPrescriptionPage.tsx](file:///D:/careid/doctor_web/src/pages/treatment-offers/TreatmentOfferPrescriptionPage.tsx) | Removed `Screen Interactions` button, `CLINICAL SAFETY ALERT` / `Safety screening incomplete` banners, and debounced screening effect; preserved validation, `Confirm & Issue Prescription`, `Save Draft`, and redirect to `/records/prescriptions`. |
| [prescription.service.ts](file:///D:/careid/backend/src/modules/prescription/prescription.service.ts) | Replaced generic screening-required `BadRequestException` message at line 522 with `buildScreeningRejectionMessage(screening)` (lines 933–972) so genuine rejections display the exact clinical/ownership reason. |

---

## 3. Build & Test Verification

- **Backend Unit Tests:** `npx jest src/modules/prescription/tests/prescription.service.spec.ts src/modules/prescription/tests/subject-screening.spec.ts --no-coverage` — **2 suites, 47/47 tests passed**.
- **Doctor Web Build:** `npm run build` (`tsc -b && vite build`) — **PASS** (`0` errors, 1722 modules transformed).
- **Local Integration Stack:** `careid-integration-backend` (Healthy), `careid-integration-doctor-web` (Running), `careid-integration-postgres` (Healthy, all clinical data & volumes preserved).

---

## 4. Live Antigravity Browser QA & Screenshot Evidence

Verified on `http://localhost:5173` as **Dr. Sarah Jenkins, MD** across `360px`, `393px`, `412px`, `768px`, `1280px`, and `1920px`:

1. **Initial Modal (Clean UI):** No `RX-09` panel, no `Run Safety Screening` / `Screen Interactions` button, no generic screening-required warning; allergy info and all form controls visible ([03_after_test1_initial_modal.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/03_after_test1_initial_modal.png)).
2. **Eligible Patient Direct Issuance (`FAMILY_MEMBER`: `Phase3A Synthetic Family B 5492898`):**
   - **Modal (`+ New Entry`):** `Cetirizine Final QA` (`10 mg`, `Once daily`, `7 days`) submitted directly -> `POST .../prescriptions` **201 Created** (`id: 27215acb-9474-4131-be22-302e52242e7b`), success toast displayed, single row in Prescription History ([04_after_test2_modal_created.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/04_after_test2_modal_created.png)).
   - **Standalone Page (`/records/prescriptions/new`):** `Cetirizine Page Final QA` (`10 mg`, `Once daily`, `5`) submitted directly -> **201 Created** (`id: f49c8f5c-c590-449d-a440-35a25a9627c5`), redirected to `/records/prescriptions?...`, single row in history ([05_after_test2_page_redirected.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/05_after_test2_page_redirected.png)).
3. **Originally Failing `SELF` Patient (`aa2ede22-e198-4283-aa73-dbdfc3e01429`):**
   - Legitimate backend restrictions remain enforced (documented `Penicillin allergy` + unverified legacy/standalone record `01cf173f-0954-403a-abf9-75f051c34979`). Submitting `Amoxicillin` returned **400 Bad Request** and displayed the exact clinical/ownership reasons in the modal with no misleading success message ([06_after_test3_actual_rejection_reason.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/06_after_test3_actual_rejection_reason.png)).
4. **Unauthorized / Invalid Patient (`00000000-0000-0000-0000-000000000099`):** Blocked (`404` on fetch, `400` on submit) with error banner ([07_after_test3_invalid_patient_blocked.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/07_after_test3_invalid_patient_blocked.png)).
5. **Responsive Viewports (`360px`–`1920px`):** Zero horizontal overflow, modal scrolls cleanly, footer buttons wrap/align without clipping ([08_after_test4_modal_360px_footer.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/08_after_test4_modal_360px_footer.png), [09_after_test4_modal_360px_top.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/09_after_test4_modal_360px_top.png), [10_after_test4_modal_1280px.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/10_after_test4_modal_1280px.png)).

---

## 5. Remaining Legitimate Restrictions

- **Record `01cf173f-0954-403a-abf9-75f051c34979`** (`Prescription for Z00.00 Synthetic QA Test` / `QA-DOCWEB-E2E-20261215 Vitamin Test`) on `aa2ede22-e198-4283-aa73-dbdfc3e01429` (`SELF`) has `family_member_id IS NULL`, `appointment_id IS NULL`, and `encounter_id IS NULL`. Until an authorized admin retires or reconciles this synthetic QA record, `SELF` active prescription issuance for `aa2ede22-e198-4283-aa73-dbdfc3e01429` will continue to be legitimately blocked (while `Save Draft` remains permitted).
