# CareID — Patient App & Doctor App Bugs #1–8 + Insurance OCR & Clinical History QA Report

**Date:** 2026-12-17  
**Environment:** Local Integration (`http://127.0.0.1:3001/api/v1`, `careid_integration_db`)  
**Physical Android Device:** `0025565BN000479` (`A001T`, Android 16 / API 36)  
**Installed Package IDs (Verified Distinct):**
- Patient App (`CAREID_patient_app`): `com.example.care_id_doctor_app`
- Doctor App (`CAREID_doctor_app`): `com.careid.doctor`  
**Evidence Directory:** [patient_insurance_doctor_bugs_1_to_8](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8)

---

## 1. Doctor App Bugs PDF (#1–8) Mapping (`D:\careid\CareID Patient App Bugs.pdf`, Page 2)

| PDF Bug # | PDF Description | Existing Code / Root Cause | Status |
|---|---|---|---|
| **#1** | Veterinary Records Appearing in Human Patient Medical Records (`Northside Veterinary Hospital & Specialty Clinic`, duplicate `pet_id = NULL` record) | `ocr.repository.ts` created `MedicalRecord` with hardcoded `petId: null` on OCR approval; `MedicalRecordService.getRecords` / `getRecordById` did not filter/block veterinary records with `petId = null`, and `createRecord` did not reject veterinary categories missing `petId`. | **PASS** |
| **#2** | Incorrect Doctor Name on Access Verified Screen (`Welcome, Dr. Vance.` instead of `Dr. Sarah Jenkins, MD`) | `verification_success_screen.dart` fell back to `'Dr. Vance'` when `_doctorName` was empty. Removed `'Dr. Vance'` fallback and verified real authenticated name (`Dr. Sarah Jenkins, MD`). | **PASS** |
| **#3** | Fake Patient Ratings and Incorrect Fallback Information (`INTERNAL RATING` 5-star box; fallback `34y / Other`) | `patient_directory_screen.dart` rendered a hardcoded 5-star `INTERNAL RATING` card for human patients and defaulted missing gender to `'Unknown'` / `'Not Specified'`. Removed rating box; missing age shows `Age unavailable`, missing gender shows `Not recorded` (`patient_avatar_helper.dart`). | **PASS** |
| **#4** | **Skipped in source PDF** (Page 2 jumps directly from `3.` to `5.`) | No item `#4` exists in `CareID Patient App Bugs.pdf` (Page 2, `CareID Doctor App – Complete List of Identified Bugs`). Not invented. | **N/A (Skipped in PDF)** |
| **#5** | Fake Active Devices on Security & Privacy Screen (`iPhone 14 Pro`, `MacBook Air M2`) | `security_privacy_screen.dart` hardcoded `iPhone 14 Pro` & `MacBook Air M2` with local `_macbookRevoked` state. Replaced with real `AuthService().getActiveSessions()` (`GET /auth/sessions`) & `revokeSession(id)`. | **PASS** |
| **#6** | Incorrect Patient ID Display (`HV-ID` showing phone number instead of `PT-...`) | `doctor.service.ts` lines 1794, 1846, 2129 returned `p.user?.phone || p.id` as `patientNumber`, and `patient_directory_screen.dart` displayed `HV-ID: ${patient.careId}`. Updated backend to `p.patientNumber || p.id` and UI label to `CareID: ${patient.careId}`. | **PASS** |
| **#7** | Hardcoded Patient Behaviour Information (`Behaviour: Normal`) | `patient_profile_screen.dart` hardcoded `_buildInfoRow(label: 'Behaviour', pillText: 'Normal')`. Removed fabricated row. | **PASS** |
| **#8** | Upcoming Appointments Tab Locked to Single Date (`Upcoming | 61`) | `appointments_overview_screen.dart` counted all `>= todayStr` upcoming appointments for the badge, but `_filteredItems` always filtered `extractCalendarDate(...) == selectedDateStr`. Defaulted Upcoming tab to `All Upcoming Dates` unless user explicitly picks a date. | **PASS** |

---

## 2. Database Investigation Results (Read-Only Audit + Authorized CMS Update)

### Veterinary Records with `pet_id = NULL` (Bug #1)
Read-only PostgreSQL query on `medical_records` + `medical_encounters` for `patient_profile_id = aa2ede22-e198-4283-aa73-dbdfc3e01429` (`PhaseThreeA Synthetic54928981`):
- **Corrupted Duplicate #1:** `b880e36b-ca8f-47c3-a928-c8dec93e856a` (`pet_id = NULL`, `Northside Veterinary Hospital & Specialty Clinic Medical Record`, `[OCR-VERIFIED:3789c67b-c2d9-4100-8f55-1b881c85f9b8]`) — duplicate of `8e437f0e-650f-4942-a270-fbddc5d3e9aa` (`pet_id = 04de6a65-63a3-4d52-b348-d23140db6ead`, pet `Luna Vet E2E` owned by `192239e8-c2cc-4fa6-bd56-818eec7ab6da`).
- **Corrupted Duplicate #2:** `ad493f7b-1fb8-471a-8185-8bf827493a08` (`pet_id = NULL`, `SUMMIT VETERINARY HOSPITAL & ANIMAL CLINIC`, `[OCR-VERIFIED:30c9dc74-d4aa-41d8-9bc8-bf5dbbd6465a]`) — duplicate of `d7c56127-76a7-42ef-bbe8-bf7d641f6783` (`pet_id = 04de6a65-63a3-4d52-b348-d23140db6ead`).
- **Mitigation:** Left existing clinical rows untouched; enforced `isVeterinaryClinicalRecord()` filtering in `MedicalRecordService.getRecords()`, `getRecordById()`, `DoctorService`, and prevented future creation in `ocr.repository.ts` & `MedicalRecordService.createRecord()`. Live `GET /api/v1/medical-records` for `+16505557863` returned `Human records count=19, vetLeakCount=0`.

### CMS Policies Branding & Duplicates (Task A1)
- `cms_policies` contained 3 duplicate `PRIVACY v2.4` rows and 3 duplicate `TERMS v3.1` rows with `Terms & Conditions of Service for CareID Health Vault 360.`.
- Updated `TERMS` content in `cms_policies` to `Terms & Conditions of Service for CareID.` (preserving `v3.1` and all `security_consent_records`).
- Updated `CmsService.getPolicies()` and `terms_privacy_policy_page.dart` to deduplicate by `(policyType, version)`.

### Insurance Card Ownership & Persistence (Task A2)
- Verified in `insurance_policies`: `1 row` created for `Synth Device Three` (`ce83f497-0cce-4c49-9bbc-1cbf0bbe18e0`), `provider_name = 'SynthCare Health'`, `policy_number = 'POL-CAM-99421'`, `status = 'DRAFT'`, `verification_status = 'PENDING'`.

---

## 3. Modified Files

### Backend (`D:\careid\backend`)
- [medical-record.service.ts](file:///D:/careid/backend/src/modules/medical-record/application/use-cases/medical-record.service.ts)
- [ocr.repository.ts](file:///D:/careid/backend/src/modules/ocr/infrastructure/database/ocr.repository.ts)
- [doctor.service.ts](file:///D:/careid/backend/src/modules/doctor/application/use-cases/doctor.service.ts)
- [cms.service.ts](file:///D:/careid/backend/src/modules/cms/application/use-cases/cms.service.ts)
- [vet-isolation-and-cms.spec.ts](file:///D:/careid/backend/src/modules/medical-record/tests/vet-isolation-and-cms.spec.ts)

### Patient App (`D:\careid\CAREID_patient_app`)
- [terms_privacy_policy_page.dart](file:///D:/careid/CAREID_patient_app/lib/features/profile/presentation/pages/terms_privacy_policy_page.dart)
- [insurance_manual_review_page.dart](file:///D:/careid/CAREID_patient_app/lib/features/insurance/presentation/pages/insurance_manual_review_page.dart)
- [insurance_dashboard_page.dart](file:///D:/careid/CAREID_patient_app/lib/features/insurance/presentation/pages/insurance_dashboard_page.dart)
- [terms_dedup_and_insurance_status_test.dart](file:///D:/careid/CAREID_patient_app/test/terms_dedup_and_insurance_status_test.dart)

### Doctor App (`D:\careid\CAREID_doctor_app`)
- [verification_success_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/auth/verification_success_screen.dart)
- [patient_avatar_helper.dart](file:///D:/careid/CAREID_doctor_app/lib/core/widgets/patient_avatar_helper.dart)
- [patient_directory_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/patients/patient_directory_screen.dart)
- [patient_profile_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/patients/patient_profile_screen.dart)
- [security_privacy_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/profile_settings/security_privacy_screen.dart)
- [appointments_overview_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/appointments/appointments_overview_screen.dart)
- [doctor_bugs_1_to_8_test.dart](file:///D:/careid/CAREID_doctor_app/test/doctor_bugs_1_to_8_test.dart)

---

## 4. Automated & Live Verification Results

| Check | Result | Details |
|---|---|---|
| Backend Jest (`vet-isolation-and-cms.spec.ts`) | **PASS (4/4)** | Vet record creation without `petId` rejected, `getRecords` & `getRecordById` block `petId=null` vet leaks, CMS policies deduplicated |
| Backend Jest (`health-onboarding.spec.ts`, `doctor-patient-management.spec.ts`) | **PASS (28/28)** | All onboarding DTO and doctor patient management tests pass |
| Patient App Flutter Tests (`signup_and_health_info_test.dart`, `terms_dedup_and_insurance_status_test.dart`) | **PASS (6/6)** | Signup, clinical dialogs, ToS/Privacy validation, insurance verification status |
| Doctor App Flutter Tests (`doctor_bugs_1_to_8_test.dart`) | **PASS (3/3)** | No `Dr. Vance`, gender fallback `Not recorded`, multi-date upcoming filter |
| Live API Verification (`http://127.0.0.1:3001/api/v1`) | **PASS** | CMS count=2 (`CareID`), `vetLeakCount=0`, `POST /medical-records` vet without `petId` -> 400, `patientNumber=PT-...` |

---

## 5. Physical Device Verification (`0025565BN000479`)

### Patient App (`com.example.care_id_doctor_app`)
- **Task A1 (Terms Branding & Deduplication):** **PASS** — Shows 2 cards (`Terms v3.1`, `Privacy v2.4`) with `Terms & Conditions of Service for CareID.` ([01_patient_terms_privacy_dedup.png](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8/01_patient_terms_privacy_dedup.png)).
- **Task A2 (Insurance Camera → Preview → OCR → Review → Save → Persist):** **PASS** — Real Android camera captured photo → `Document Preview` ([02_insurance_camera_preview.png](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8/02_insurance_camera_preview.png)) → OCR processing → `Review Insurance Details` → edited & saved `SynthCare Health` (`POL-CAM-99421`) → Insurance Dashboard displays `PENDING VERIFICATION` ([04_insurance_dashboard_saved.png](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8/04_insurance_dashboard_saved.png)) → persisted after app force-stop & restart ([05_insurance_persisted_after_restart.png](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8/05_insurance_persisted_after_restart.png)).

### Doctor App (`com.careid.doctor`)
- **Bug #2 (Access Verified Doctor Name):** **PASS** — Displays `Welcome, Dr. Sarah Jenkins, MD.` ([06_doctor_access_verified.png](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8/06_doctor_access_verified.png)).
- **Bugs #3 & #6 (Directory Ratings, Age/Gender, `PT-...` CareID):** **PASS** — No `INTERNAL RATING`, `CareID: PT-CAREID-2026-0004`, real DOB/gender ([07_doctor_patient_directory.png](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8/07_doctor_patient_directory.png)).
- **Bug #7 & Task C1 (No `Behaviour: Normal` + Patient-Reported Clinical History):** **PASS** — `Patient-Reported Clinical History` displays `Asthma`, `Heart Disease`, and `SynthPollen (Sneezing)` matching PostgreSQL ([08_doctor_patient_profile.png](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8/08_doctor_patient_profile.png)); `Other Relevant Info` has no `Behaviour` row ([08b_doctor_patient_profile_no_behaviour.png](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8/08b_doctor_patient_profile_no_behaviour.png)).
- **Bug #8 (Upcoming Appointments Across Dates & Reschedule):** **PASS** — `Upcoming 61` + `All Upcoming Dates` displays future appointments across dates ([09_doctor_upcoming_appointments.png](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8/09_doctor_upcoming_appointments.png)); `Reschedule Appointment` opened for future `2031-07-19` slot ([10_doctor_reschedule.png](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8/10_doctor_reschedule.png)); `View Details` opened ([11_doctor_appointment_details.png](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8/11_doctor_appointment_details.png)). Note: full end-to-end appointment cancellation mutation was not executed on existing appointments to preserve test schedule data.
- **Bug #5 (Security & Privacy Active Sessions):** **PASS** — Displays real backend `/auth/sessions` (`CareID Mobile App (Android)`, `Windows • Chrome`) with `Revoke` action; no `iPhone 14 Pro` or `MacBook Air M2` ([12_doctor_security_active_sessions.png](file:///D:/careid/audit_reports/evidence/patient_insurance_doctor_bugs_1_to_8/12_doctor_security_active_sessions.png)).
