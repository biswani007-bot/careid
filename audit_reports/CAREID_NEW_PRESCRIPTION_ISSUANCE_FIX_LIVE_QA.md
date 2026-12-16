# CareID — Fix New Prescription Issuance Block Live QA Report

**Date:** 2026-12-16  
**Environment:** Local Integration (`http://localhost:5173`, Backend `http://localhost:3001/api/v1`, DB `careid_integration_db`)  
**Authenticated Clinician:** Dr. Sarah Jenkins, MD (`Metro General Hospital`, `+16505550003`)  

---

## 1. Exact Root Cause

1. **Historical Record (`01cf173f-0954-403a-abf9-75f051c34979`):**  
   `PhaseThreeA Synthetic54928981` (`aa2ede22-e198-4283-aa73-dbdfc3e01429`, `SELF`) has 10 `ACTIVE` `SELF` prescriptions: 9 have verified appointment/encounter links, and 1 older synthetic QA record (`01cf173f-0954-403a-abf9-75f051c34979`, `Prescription for Z00.00 Synthetic QA Test`, `QA-DOCWEB-E2E-20261215 Vitamin Test`) has `family_member_id = NULL`, `appointment_id = NULL`, and `encounter_id = NULL`.
2. **Conflated Validation in `PrescriptionService.create()` (`D:\careid\backend\src\modules\prescription\prescription.service.ts`):**
   - `getSubjectCurrentMedications()` (`prescription.repository.ts`) properly excludes unlinked `SELF` prescriptions from `currentMedicationNames` and flags `ambiguous = true` -> `MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED` in `missingData`, causing `checkInteractions()` to return `screeningStatus: 'INCOMPLETE'`.
   - However, `PrescriptionService.create()` previously checked `if (screening.screeningStatus !== 'COMPLETE' || screening.severity === 'MAJOR')` and threw `BadRequestException` globally—blocking **new** `ACTIVE` prescriptions even when:
     - Doctor authorization, clinical subject identity (`Identity Verified`), and new prescription ownership were valid;
     - Documented allergies (`Penicillin allergy`) and verified current medications (9 linked `SELF` prescriptions) were available and checked;
     - There were no `MAJOR` clinical findings or missing allergy/medication availability blockers.

---

## 2. Solution & Modified Files

Separated **new prescription authorization & active safety blockers** from **unresolved historical record flags**:

| File | Change |
|---|---|
| [prescription.service.ts](file:///D:/careid/backend/src/modules/prescription/prescription.service.ts#L521-L532) | In `create()`, filtered `MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED` out of `blockingMissingData` while keeping all other `missingData` blockers (`ALLERGY_DATA_UNAVAILABLE`, `ALLERGY_HISTORY_NOT_DOCUMENTED`, `MEDICATION_DATA_UNAVAILABLE`, `MEDICATION_HISTORY_NOT_DOCUMENTED`) and `screening.severity === 'MAJOR'` strictly enforced. `getSubjectCurrentMedications()`, `getSubjectScreeningData()`, and `checkInteractions()` remain unchanged so unverified legacy records are never trusted as verified or silently converted to `COMPLETE`. |
| [prescription.service.spec.ts](file:///D:/careid/backend/src/modules/prescription/tests/prescription.service.spec.ts#L110-L127) | Added unit test verifying `ACTIVE` issuance succeeds when only historical `MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED` is flagged, while `MAJOR` allergy conflicts (`Amoxicillin` vs `Penicillin allergy`) are still rejected. |

**Database Integrity:** Legacy record `01cf173f-0954-403a-abf9-75f051c34979` was **not** deleted, modified, or reassigned (verified unchanged in `careid_integration_db`).

---

## 3. Build & Unit Test Results

- **Backend Prescription Tests:** `npx jest src/modules/prescription/tests/prescription.service.spec.ts src/modules/prescription/tests/subject-screening.spec.ts src/modules/prescription/tests/synthetic-retirement.spec.ts --no-coverage` -> **PASS** (`3 suites, 55/55 tests passed`).
- **Backend Build:** `npm run build` (`nest build`) -> **PASS** (exit code `0`).
- **Doctor Web Build:** `npm run build` (`tsc -b && vite build`) -> **PASS** (exit code `0`).
- **Docker Integration:** `docker compose -f docker-compose.integration.yml up -d --build backend` -> **PASS** (`careid-integration-backend` rebuilt and started; PostgreSQL volumes and clinical records preserved).

---

## 4. Live Browser QA Results (`http://localhost:5173`)

### Test A — Original Patient (`PhaseThreeA Synthetic54928981`, `SELF`: `aa2ede22-e198-4283-aa73-dbdfc3e01429`)
- **Initial Modal:** Displayed `SELF` and `Identity Verified` (`PhaseThreeA Synthetic54928981`, CareID `#+16505557863`). No `RX-09` panel, no `Run Safety Screening` button, and no historical ownership error on initial load.
- **Modal Issuance (`Cetirizine SELF QA`):** Filled `10 mg`, `Once daily`, `7 days`, `Allergic rhinitis`, confirmed patient, clicked `Confirm & Issue Prescription` -> `POST .../prescriptions` returned **`201 Created`** (`id: 61205038-1d29-43e7-950f-c8a5ea59e06f`, `recipientType: "SELF"`), showed toast `"Prescription for Prescription for Allergic rhinitis created and saved successfully."`, closed modal, refreshed Prescription History (`24` -> `25`), and displayed `Cetirizine SELF QA` (`count === 1`).
- **Standalone Page Issuance (`Loratadine SELF Page QA`):** Submitted at `/records/prescriptions/new` -> **`201 Created`** (`id: 67f547e8-c903-4890-baf3-24285df4be5c`), redirected to `/records/prescriptions?...`, showed toast `"Electronic prescription officially issued, signed, and committed."`, and displayed `Loratadine SELF Page QA` (`count === 1`).

### Test B — Family Member Regression (`Phase3A Synthetic Family B 5492898`, `9f04b6e4-d282-4cc0-b26f-9f491d14654f`)
- Submitted `Cetirizine Family QA` via `+ New Entry` -> **`201 Created`** (`id: 0c49cf1b-6532-42e1-aabd-868ee4e4a17c`, `recipientType: "FAMILY_MEMBER"`), appeared in family member history (`count === 1`), and `Cetirizine SELF QA` did **not** appear in family member history (`0` matches).

### Test C — Negative Tests
- **Missing Required Fields:** Empty Medication Name submit blocked by validation (`0` POST requests fired).
- **Documented Allergy Conflict (`Amoxicillin` on `SELF`):** Returned **`400 Bad Request`** and displayed exact error banner: `"Cannot issue active prescription: Allergy contraindication: Amoxicillin conflicts with documented allergy "Penicillin allergy" (Documented patient allergy to Penicillin allergy conflicts with prescribed Amoxicillin. High risk of anaphylaxis or severe hypersensitivity reaction.). You may save as a draft until resolved."` with no success toast.
- **Invalid Patient (`00000000-0000-0000-0000-000000000099`):** `GET` returned `404 Not Found`; `POST` returned **`400 Bad Request`** (`"clinicalSubjectId must be a UUID, bookingAccountId must be a UUID"`) with no success message.

### Test D — Responsive UI (`360px`, `393px`, `412px`, `768px`, `1280px`, `1920px`)
- Modal fit inside every viewport (`modalFitsWidth: true`), scrolled cleanly, and all footer buttons (`Cancel`, `Save Draft`, `Confirm & Issue Prescription`) remained accessible without clipping or horizontal overflow.

---

## 5. Screenshot Evidence

Saved in `D:\careid\audit_reports\evidence\new_prescription_issuance_fix\`:
- Before screenshots (previous state): `D:\careid\audit_reports\evidence\prescription_warning_fix\01_before_self_initial_modal.png`, `02_before_self_generic_warning.png`
- [01_testA_initial_modal.png](file:///D:/careid/audit_reports/evidence/new_prescription_issuance_fix/01_testA_initial_modal.png)
- [02_testA_self_issued_success.png](file:///D:/careid/audit_reports/evidence/new_prescription_issuance_fix/02_testA_self_issued_success.png)
- [03_testA_self_page_redirect.png](file:///D:/careid/audit_reports/evidence/new_prescription_issuance_fix/03_testA_self_page_redirect.png)
- [04_testB_family_member_success.png](file:///D:/careid/audit_reports/evidence/new_prescription_issuance_fix/04_testB_family_member_success.png)
- [05_testC_allergy_conflict_blocked.png](file:///D:/careid/audit_reports/evidence/new_prescription_issuance_fix/05_testC_allergy_conflict_blocked.png)
- [06_testC_invalid_patient_blocked.png](file:///D:/careid/audit_reports/evidence/new_prescription_issuance_fix/06_testC_invalid_patient_blocked.png)
- [07_testD_responsive_360px.png](file:///D:/careid/audit_reports/evidence/new_prescription_issuance_fix/07_testD_responsive_360px.png)
- [08_testD_responsive_1280px.png](file:///D:/careid/audit_reports/evidence/new_prescription_issuance_fix/08_testD_responsive_1280px.png)

**Remaining Blockers:** None for eligible prescriptions; legacy record `01cf173f-0954-403a-abf9-75f051c34979` remains isolated from `currentMedicationNames` until reconciled.
