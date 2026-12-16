# CareID Doctor Web — Prescription Modal Warning Fix Live QA Report

**Date:** 2026-12-16  
**Environment:** Local Integration (`http://localhost:5173`, Backend `http://localhost:3001/api/v1`)  
**Authenticated Clinician:** Dr. Sarah Jenkins, MD (`Metro General Hospital`, `+16505550003`)  

---

## 1. Root Cause Analysis

Reproduction in Antigravity's interactive browser confirmed the exact origin of:
> `Prescription issuance requires completed clinical safety screening and resolution of major findings`

- **Origin:** **Backend `BadRequestException` (HTTP 400)** at [prescription.service.ts](file:///D:/careid/backend/src/modules/prescription/prescription.service.ts#L521-L523). It was **not** hardcoded frontend text, **not** stale frontend state, and **not** a cached build.
- **Trigger:** When issuing an `ACTIVE` (`!isDraft`) prescription, `PrescriptionService.create()` automatically runs `this.checkInteractions(...)` server-side. When `screening.screeningStatus !== 'COMPLETE'` (e.g., `MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED` or `ALLERGY_HISTORY_NOT_DOCUMENTED`) or `screening.severity === 'MAJOR'` (e.g., `Amoxicillin` conflicting with documented `Penicillin allergy`), line 522 previously threw the generic message:
  `'Prescription issuance requires completed clinical safety screening and resolution of major findings'`
  which misled doctors into thinking they needed to manually trigger a separate safety-screening step.
- **Initial Modal State:** Verified that [NewMedicationOrderModal.tsx](file:///D:/careid/doctor_web/src/components/shared/NewMedicationOrderModal.tsx) does **not** display any screening-required warning upon opening; only the patient's allergy banner is shown.

---

## 2. Modified Files

| File | Change |
|---|---|
| [prescription.service.ts](file:///D:/careid/backend/src/modules/prescription/prescription.service.ts) | Replaced the generic `BadRequestException` string at line 522 with `this.buildScreeningRejectionMessage(screening)` (lines 933–972), surfacing actual allergy contraindications, major drug interactions, duplicate therapy alerts, and specific missing/unverified clinical history reasons (`ALLERGY_DATA_UNAVAILABLE`, `ALLERGY_HISTORY_NOT_DOCUMENTED`, `MEDICATION_DATA_UNAVAILABLE`, `MEDICATION_HISTORY_NOT_DOCUMENTED`, `MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED`). Mandatory backend safety checks remain fully enforced. |

*(No changes needed in `NewMedicationOrderModal.tsx` or `TreatmentOfferPrescriptionPage.tsx`; obsolete manual screening panels/buttons were already removed and `doctor_web` had zero remaining obsolete screening prompts.)*

---

## 3. Build & Unit Test Results

- **Backend Unit Tests:** `npx jest src/modules/prescription/tests/prescription.service.spec.ts src/modules/prescription/tests/subject-screening.spec.ts --no-coverage` -> **PASS** (`2 passed, 47/47 tests passed`).
- **Doctor Web Build:** `npm run build` (`tsc -b && vite build`) in `D:\careid\doctor_web` -> **PASS** (exit code `0`, 1722 modules transformed).
- **Docker Integration:** `docker compose -f docker-compose.integration.yml up -d --build backend doctor-web` -> **PASS** (`careid-integration-backend` Healthy, `careid-integration-doctor-web` Running; PostgreSQL volumes and clinical records preserved).

---

## 4. Before & After Screenshots

- **Before (`SELF` initial modal):** [01_before_self_initial_modal.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/01_before_self_initial_modal.png)
- **Before (`SELF` generic misleading warning on submit):** [02_before_self_generic_warning.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/02_before_self_generic_warning.png)
- **After Test 1 (Initial Modal, clean UI + allergy banner):** [03_after_test1_initial_modal.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/03_after_test1_initial_modal.png)
- **After Test 2A (Modal direct `Confirm & Issue` -> `201 Created`):** [04_after_test2_modal_created.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/04_after_test2_modal_created.png)
- **After Test 2B (Standalone `/records/prescriptions/new` -> `201 Created` + redirect):** [05_after_test2_page_redirected.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/05_after_test2_page_redirected.png)
- **After Test 3A (`SELF` actual clinical rejection reason on `Amoxicillin`):** [06_after_test3_actual_rejection_reason.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/06_after_test3_actual_rejection_reason.png)
- **After Test 3B (Invalid patient `00000000-0000-0000-0000-000000000099` blocked):** [07_after_test3_invalid_patient_blocked.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/07_after_test3_invalid_patient_blocked.png)
- **After Test 4 (Responsive `360px` footer & top, `1280px`):** [08_after_test4_modal_360px_footer.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/08_after_test4_modal_360px_footer.png), [09_after_test4_modal_360px_top.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/09_after_test4_modal_360px_top.png), [10_after_test4_modal_1280px.png](file:///D:/careid/audit_reports/evidence/prescription_warning_fix/10_after_test4_modal_1280px.png)

---

## 5. Browser Testing Evidence

### Test 1 — Initial Modal (`FAMILY_MEMBER`: `Phase3A Synthetic Family B 5492898`)
- Confirmed `RX-09` panel, `Run Safety Screening` / `Screen Interactions` buttons, and `"Prescription issuance requires completed clinical safety screening"` warning are **absent**.
- Confirmed allergy caution banner (`"Allergy information not documented. Exercise clinical caution before dispensing medications; verify known contraindications directly with the patient."`) and all form fields/buttons (`Cancel`, `Save Draft`, `Confirm & Issue Prescription`) are visible.

### Test 2 — Direct Prescription Creation (Both Entry Points)
- **Entry Point A (`/records/prescriptions` -> `+ New Entry`):** Submitted `Cetirizine Final QA` (`10 mg`, `Once daily`, `7 days`, `Allergic rhinitis`) directly -> `POST .../prescriptions` returned **201 Created** (`id: 27215acb-9474-4131-be22-302e52242e7b`, `status: ACTIVE`), displayed toast `"Prescription for Prescription for Allergic rhinitis created and saved successfully."`, closed modal, and rendered 1 row (`e-Rx #27215ACB`) in Prescription History with zero duplicates.
- **Entry Point B (`/records/prescriptions/new`):** Verified no `Screen Interactions` button or generic screening warning; submitted `Cetirizine Page Final QA` (`10 mg`, `Once daily`, `5`) -> **201 Created** (`id: f49c8f5c-c590-449d-a440-35a25a9627c5`, `status: ACTIVE`), automatically redirected to `/records/prescriptions?...`, and rendered 1 row (`e-Rx #F49C8F5C`) in Prescription History.

### Test 3 — Error Handling & Backend Restrictions
- **Required-field validation:** Empty submit blocked by native HTML5 validation (`0` POST requests fired).
- **Genuine clinical safety rejection (`SELF`: `PhaseThreeA Synthetic54928981`, `aa2ede22-e198-4283-aa73-dbdfc3e01429`):** Submitting `Amoxicillin` (`500 mg`, `Twice daily (BID)`, `7 days`) returned **400 Bad Request** and displayed the exact clinical reason in the modal:
  > `Cannot issue active prescription: Allergy contraindication: Amoxicillin conflicts with documented allergy "Penicillin allergy" (Documented patient allergy to Penicillin allergy conflicts with prescribed Amoxicillin. High risk of anaphylaxis or severe hypersensitivity reaction.); patient has prior prescriptions with unverified subject ownership or content. You may save as a draft until resolved.`
  No generic screening prompt and no misleading success message appeared.
- **Invalid/Unauthorized patient (`00000000-0000-0000-0000-000000000099`):** `GET` returned **404 Not Found**; submitting was blocked with **400 Bad Request** (`"clinicalSubjectId must be a UUID, bookingAccountId must be a UUID"`) and no success message.

---

## 6. Responsive QA (`NewMedicationOrderModal`)

| Viewport | `html` Width | `body` Width | Dialog Fits | Footer Buttons Fit | Result |
|---|---|---|---|---|---|
| `360x800` | `360` | `360` | `true` | `true` (wraps cleanly onto 2 rows) | **PASS** |
| `393x852` | `393.6` | `393.6` | `true` | `true` | **PASS** |
| `412x915` | `412` | `412` | `true` | `true` | **PASS** |
| `768x1024` | `768` | `768` | `true` | `true` (single row) | **PASS** |
| `1280x800` | `1280` | `1280` | `true` | `true` (single row) | **PASS** |
| `1920x1080` | `1920` | `1920` | `true` | `true` (single row) | **PASS** |

---

## 7. Remaining Issues

- **Clinical data note on `SELF` synthetic account (`aa2ede22-e198-4283-aa73-dbdfc3e01429`):** That test account intentionally has legacy unlinked prescriptions (`MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED`) and a `Penicillin allergy`, so active issuance for `SELF` (or penicillin-class drugs) is legitimately blocked by backend safety checks while `Save Draft` remains available.
- **Invalid patient load on `/records/prescriptions/new`:** When navigating directly to `/records/prescriptions/new?patientId=<invalid>`, `GET /doctors/patients/<id>` returns `404` while the page still renders the form shell and blocks on `POST` (`400`); optionally could show an upfront 404/unauthorized state on load in a future cleanup.
