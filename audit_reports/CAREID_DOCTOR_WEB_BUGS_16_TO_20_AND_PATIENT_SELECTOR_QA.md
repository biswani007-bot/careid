# CareID Human Doctor Web — Bugs #16–20 & Change Patient UI QA Report

**Date:** 2026-12-16  
**Environment:** Local Integration (`http://localhost:5173`, Backend `http://localhost:3001/api/v1`)  
**Authenticated Clinician:** Dr. Sarah Jenkins, MD (`Metro General Hospital`, `+16505550003`)  

---

## 1. Bug-by-Bug Root Cause & Modified Files

| Item | Status | Root Cause | Modified File(s) |
|---|---|---|---|
| **Bug #16 — Lab Records Age & DOB** | **PASS** | `LabReportPage.tsx` omitted `Date of Birth` and `Age` from the header and `Report Metadata` card, leaving only OCR-extracted notes. Added explicit `Date of Birth` (`YYYY-MM-DD`) and calculated `Age` (`calculateAge(dob)`) fields so neither is omitted or swapped. | [LabReportPage.tsx](file:///D:/careid/doctor_web/src/pages/records/LabReportPage.tsx) |
| **Bug #17 — Truncated Blood Pressure (`140/ mmHg`)** | **PASS** | `extractLatestVitalsFromRecords` and `extractLatestVitalsFromVitalsList` in `patientService.ts` passed raw partial BP strings (e.g. `"140/"`) or systolic-only values directly, and `MedicalRecordsPage.tsx` always rendered `mmHg` below `'—'`. Added `formatBloodPressureValue()` requiring valid positive `systolic/diastolic` pairs and displaying `Unavailable` (without `mmHg`) when incomplete. | [patientService.ts](file:///D:/careid/doctor_web/src/services/patientService.ts), [MedicalRecordsPage.tsx](file:///D:/careid/doctor_web/src/pages/records/MedicalRecordsPage.tsx) |
| **Bug #18 — `/appointments` Route 404** | **PASS** | `routes/index.tsx` registered `/appointments/:id` (`AppointmentDetailsPage`) under the Human workspace without registering `/appointments`. Mounted `TreatmentOffersDashboardPage` at `/appointments` inside the `HUMAN` `RoleRouteGuard` + `PatientLayout`. | [routes/index.tsx](file:///D:/careid/doctor_web/src/routes/index.tsx) |
| **Bug #19 — Support Ticket Button (`/support`)** | **PASS** | Verified `SupportCenterPage.tsx` (`Submit IT Support Ticket` -> `Clinical IT Support Workstation` modal -> `supportService.createTicket` -> `POST /api/v1/support/tickets`) is wired to `SupportController` (`backend/src/modules/support/presentation/controllers/support.controller.ts`), validates required fields, prevents duplicate clicks (`isSubmitting`), and persists real tickets (`201 Created`). | Verified working end-to-end (no code change needed) |
| **Bug #20 — Referrals `More Filters` (`/referrals`)** | **PASS** | `ReferralDashboardPage.tsx` line 436 previously only triggered a toast (`"Advanced referral filtering modal opened"`). Added a full `Filter Referrals` modal (`Direction`, `Status`, `Priority`, `Specialty`, `Clear Filters`, `Apply Filters`) filtering the entire `referrals` dataset with an active-count badge. | [ReferralDashboardPage.tsx](file:///D:/careid/doctor_web/src/pages/referrals/ReferralDashboardPage.tsx) |
| **Task 6 — Change Patient UI & Context Fix (`/records`)** | **PASS** | `MedicalRecordsPage.tsx` placed `Change Patient` in the summary card and only called `setSearchParams({})`, leaving `ClinicalSubjectContext` populated. Added `onChangePatient` to `ClinicalPatientSelector.tsx` beside the Clinical Subject dropdown, cleared `setSelectedSubject(null)` + `setSearchParams({})`, removed the duplicate summary-card button, and added `max-w-full [overflow-wrap:anywhere]` to `h1` to fix `360px` overhang. | [ClinicalPatientSelector.tsx](file:///D:/careid/doctor_web/src/components/ClinicalPatientSelector.tsx), [MedicalRecordsPage.tsx](file:///D:/careid/doctor_web/src/pages/records/MedicalRecordsPage.tsx) |

**Backend Changes:** None required.

---

## 2. Before / After & Browser Test Results

1. **Bug #16 (`/records/labs?patientId=aa2ede22-e198-4283-aa73-dbdfc3e01429`):**
   - **Before:** Header & `Report Metadata` showed only `Patient` and `Health ID` (no DOB/Age).
   - **After:** Header shows `DOB: 1990-01-01 | Age: 36 yrs`; `Report Metadata` shows `Date of Birth: 1990-01-01` and `Age: 36 yrs`. **PASS**.
2. **Bug #17 (`/records` Latest Vitals):**
   - **Before:** Showed `—` with `mmHg` underneath (or partial `"140/ mmHg"` for incomplete records).
   - **After:** Displays `Unavailable` cleanly without `mmHg` when incomplete, and `SYS/DIA mmHg` only when both systolic and diastolic are valid. **PASS**.
3. **Bug #18 (`/appointments`):**
   - **Before:** `HTTP 404 • ROUTE UNRECOGNIZED`.
   - **After:** Direct navigation and browser refresh both load `Treatment Offer & Clinical Consultation Lifecycle` (`94` consultations); clicking `Proceed Lifecycle` on `APT-BATCH2-001` opens `/appointments/1544bfcd-e975-46ab-b0ad-5910c57f301c` with full appointment details. **PASS**.
4. **Bug #19 (`/support`):**
   - Empty submit blocked (`0` POSTs). Submitting `"QA Support Ticket Test"` returned `POST /api/v1/support/tickets` -> **`201 Created`** (`#TKT-2026-00001`), showed toast `"Support ticket #TKT-2026-00001 submitted successfully"`, closed modal, and appeared once in `Recent Tickets` (`GET /api/v1/support/tickets?limit=10` -> `200 OK`). **PASS**.
5. **Bug #20 (`/referrals`):**
   - **Before:** Toast `"Advanced referral filtering modal opened"` with no modal.
   - **After:** Opens `Filter Referrals` modal; applying `Status=Pending` + `Priority=Urgent` filtered `17` -> `9` referrals with badge `More Filters 2`; `Clear Filters` restored `17` referrals. **PASS**.
6. **Task 6 (`Change Patient` on `/records`):**
   - `Change Patient` count = `1` (beside `Select Clinical Subject` dropdown; removed from summary card).
   - Clicking `Change Patient` cleared URL params to `/records`, reset context, and rendered `Select Patient to View Health Records`; selecting `Phase3A Synthetic Family B 5492898` loaded `Showing 1–3 of 3` records. **PASS**.

---

## 3. Regression & Build Results

- **Health Records Cleanup Regression (`/records`):** Exactly 4 tabs (`All Records | Medical | Dental | Vision`) and 3 sidebar checkboxes (`Medical Records | Dental Records | Vision Records`) remain intact. **PASS**.
- **Prescription Workflow Regression (`/records/prescriptions`):** `+ New Entry` opens `New Medication Order` with no `RX-09` panel and no `Run Safety Screening` button. **PASS**.
- **Build & Container:** `npm run build` (`tsc -b && vite build`) exited `0` (1722 modules); `docker compose -f docker-compose.integration.yml up -d --build doctor-web` succeeded (`careid-integration-doctor-web` Running, `careid-integration-backend` Healthy, `careid-integration-postgres` Healthy). **PASS**.

---

## 4. Responsive QA Results (`/records`)

| Viewport | `body` Width | Dropdown + `Change Patient` | `h1` Fits Card | Result |
|---|---|---|---|---|
| `360x800` (re-verified after fix) | `360px` | Stacks cleanly (`x=32.8`, `w=279.2`) | `308px <= 328.8px` | **PASS** |
| `393x852` | `393.6px` | Stacks cleanly (`w=312.8`) | `341.6px <= 362.4px` | **PASS** |
| `412x915` | `412px` | Stacks cleanly (`w=331.2`) | `360.0px <= 380.8px` | **PASS** |
| `768x1024` | `768px` | Same row (`y=190.1` / `188.9`) | `501.4px <= 728.8px` | **PASS** |
| `1280x800` | `1280px` | Same row (`y=141.1` / `139.9`) | `757.4px <= 1240.8px` | **PASS** |
| `1920x1080` | `1920px` | Same row (`y=141.1` / `139.9`) | `837.8px <= 1800.4px` | **PASS** |

---

## 5. Screenshot Evidence (`D:\careid\audit_reports\evidence\bugs_16_to_20_patient_selector\`)

- Before: `01_before_bug16_labs.png`, `02_before_task6_records.png`, `03_before_bug18_appointments_404.png`, `04_before_bug19_support.png`, `05_before_bug20_referrals.png`
- After: `06_after_bug16_labs.png`, `07_after_task6_records_desktop.png`, `08_after_task6_patient_selector.png`, `09_after_bug18_appointments.png`, `10_after_bug19_support_ticket.png`, `11_after_bug20_more_filters_modal.png`, `12_after_bug20_referrals_filtered.png`, `13_after_responsive_1280px.png`, `14_after_responsive_360px_fixed.png`

---

## 6. Remaining Issues

- Pre-existing unrelated note observed on `/appointments` when clicking a Treatment Offer card (`TO-2026-00005` -> `/treatment-offers/:id/status`): `GET .../financing` returned `404`.
