# CareID Doctor Web — Independent Manual QA Report (PDF Bugs #1–4)

**Date:** 2026-12-16  
**Mode:** Read-Only Audit + Manual Browser & API Verification (zero code or DB modifications)  
**Environment:** Local Integration Only (`http://localhost:5173`, `http://localhost:3001/api/v1`, `careid_integration_db`)  
**Previous Report:** `D:\careid\audit_reports\CAREID_DOCTOR_WEB_BUGS_1_TO_4_FIX_REPORT.md`  
**Final Verdict:** **PARTIALLY VERIFIED**

---

## Summary Table

| Bug | UI Verification | API Verification | DB Verification | Final Status |
|---|---|---|---|---|
| **#1** Human/Vet Records Mixing | `/dashboard`, `/records`, `/referrals`, `/reports` clean; **`Northside Veterinary` still visible in `/records/prescriptions` Clinical Timeline** | `GET /doctors/patients/aa2ede22-.../medical-records?limit=50` returned `18` human records (`0` leaked vet IDs); Vet doctor got `403` on human patient endpoint | 5 legacy vet `medical_records` with `pet_id = NULL` exist in DB (`ad493f7b-...`, `b880e36b-...`, `929608d7-...`, `d7c56127-...`, `8e437f0e-...`) | **PARTIAL (Remaining Timeline Leak)** |
| **#2** Raw JSON in `/records/prescriptions` | No raw JSON strings or `<pre>` blocks in `Prescription History` or `Clinical Timeline` | `GET /doctors/patients/aa2ede22-.../prescriptions` returned `20` items (`rxNotesWithJson: 0`) | `prescriptions` for `aa2ede22-...` verified read-only (`0` raw JSON leaked in `cleanNotes`) | **PASS** |
| **#3** Raw Analytics JSON in `/reports/outcomes` | No `<pre>` or raw JSON; displays `Total Patients (30 days): 0`, `—` for absent metrics, and formatted `Module Analytics Summary` | `GET /reports/analytics/modules/patient` returned `200` (`total: 0`, `genderDistribution: {male: 0, female: 0, other: 0}`) | Read-only verification; zero synthetic percentages | **PASS** |
| **#4** Self-Referral in `/referrals/new` | `Dr. Sarah Jenkins` excluded (`hasSarah: false`) from receiving-doctor options; eligible specialists/facilities selectable | `POST /api/v1/referrals` with `receivingDoctorId === self` returned `400` (`"A doctor cannot refer a patient to themselves"`) | `patient_referrals` remained `19` before and after QA | **PASS** |

---

## 1. Test Accounts & Roles Used (No Credentials Logged)

- **Human Doctor:** `Dr. Sarah Jenkins, MD` (`771bee09-3092-4599-9e76-fc31f97f7d05`, `HUMAN_HEALTHCARE`)
- **Veterinary Doctor:** `Dr. QA-ADMIN-E2E-20261215 Vet` (`6482df32-a148-4da7-b455-0f7f51651280`, `VETERINARY_MEDICINE`)
- **Shared Test Patient Subject:** `PhaseThreeA Synthetic54928981` (`aa2ede22-e198-4283-aa73-dbdfc3e01429`)

---

## 2. Screenshots & Evidence Paths

All screenshots saved under `D:\careid\audit_reports\docweb_manual_qa_shots\`:
- `human_dashboard.png`
- `human_records.png`
- `human_prescriptions.png`
- `human_referrals.png`
- `human_referrals_new.png`
- `human_referrals_new_with_patient.png`
- `human_reports.png`
- `human_reports_outcomes.png`
- `vet_dashboard_verified.png`
- Responsive: `responsive_refnew_1280x800.png`, `responsive_refnew_768x1024.png`, `responsive_refnew_393x852.png`, `responsive_refnew_360x800.png`

---

## 3. Clinical Data Isolation Evidence (Bug #1)

- **Human Doctor `/doctors/patients/aa2ede22-.../medical-records?limit=50`:** HTTP `200`, `18` records returned, `0` veterinary IDs.
- **Human Doctor UI (`/dashboard`, `/records`, `/referrals`, `/reports`):** `hasVetKeyword: false`.
- **Veterinary Doctor `/doctors/patients/aa2ede22-.../medical-records?limit=50`:** HTTP `403 Forbidden resource` (blocked from human patient records).
- **Remaining Defect Found:** On `/records/prescriptions?patientId=aa2ede22-e198-4283-aa73-dbdfc3e01429`, `document.body.innerText` matched `"Northside Veterinary"`.
  - **Root Cause:** `PrescriptionsPage.tsx` also renders the patient's `Clinical Timeline` via `GET /api/v1/doctors/patients/:id/timeline` (`doctor.service.ts` `getPatientTimeline`), which passes `excludePet: true` to `doctor.repository.ts` (`petId: null` only) **without** applying `isVeterinaryClinicalRecord()` to filter legacy `pet_id = NULL` veterinary `medical_records` (`929608d7-...`, `d7c56127-...`, `ad493f7b-...`, `8e437f0e-...`, `b880e36b-...`).
  - **Recommended Minimal Fix:** Apply `!this.isVeterinaryClinicalRecord(item)` (for human doctors) and `this.isVeterinaryClinicalRecord(item)` (for vet doctors) inside `doctor.service.ts` `getPatientTimeline` (or in `doctor.repository.ts` `getPatientTimeline` query).

---

## 4. Failed Network Requests Observed

- **Pre-existing Bug #5:** `136` `403 Forbidden` responses on `/dashboard` and `/reports` caused by `reportService.getDoctorScopedReports` probing `/doctors/patients/:id/medical-records` for patients without active clinical consent.
- **Intentional QA Check:** `1` `400 Bad Request` on `POST /api/v1/referrals` verifying server-side self-referral rejection.

---

## 5. Responsive Verification (`1920px`, `1440px`, `1280px`, `768px`, `393px`, `360px`)

- `hOverflow: false` across all 6 viewports on both `/reports/outcomes` and `/referrals/new`.
- Sidebar collapses cleanly on mobile (`393px`, `360px`), cards stack cleanly, and form controls remain readable and usable.

---

## 6. Final Verdict

**PARTIALLY VERIFIED** — Bugs #2, #3, and #4 are **PASS**; Bug #1 is **PARTIAL** due to `getPatientTimeline` still surfacing legacy `pet_id = NULL` veterinary records in the `Clinical Timeline` section of `/records/prescriptions`.
