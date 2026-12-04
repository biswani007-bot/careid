# CAREID Doctor App — Final Master Recovery Report (`CAREID-DOCTOR-FINAL-MASTER-RECOVERY-021`)

**Date:** 2026-12-01  
**Device:** Xiaomi Redmi 8A (`efe59a450606`)  
**APK Path:** `D:\careid\CAREID_doctor_app\build\app\outputs\flutter-apk\app-debug.apk`  
**APK SHA256:** `9CA21B6493A8713E00DECA0DD1FD0F4CF67BA0C19D02291AFE80436D1D7DE3F2`

---

## 1. Root Cause Analysis & Fixes Implemented

### A. Medical Record Category Filters (`Dental`, `Vision`, `PET`, `Lab Reports`, `Clinical Notes`, `Medical`)
- **Root Cause:** In `lib/features/medical_records/medical_records_timeline_screen.dart`, tapping the `Dental` or `Vision` filter chips pushed `DentalRecordsScreen` or `VisionRecordsScreen` (which had empty default lists and no backend API integration, plus fell back to `MockData.patients.first`) instead of filtering `_liveRecords` in-place. Additionally, `PET` was missing from `_categories`, and `_loadLiveRecords()` only fetched page 1 (`limit: 50`) without paginating subsequent pages.
- **Fix Implemented:**
  - Created `lib/core/utils/record_category_mapper.dart` (`RecordCategoryMapper.matchesCategory`) to deterministically map `All Records`, `Medical`, `Dental`, `Vision`, `PET`, `Clinical Notes`, and `Lab Reports` against backend categories (`GENERAL_MEDICAL`, `DENTAL`, `VISION`, `PET`, `LAB_REPORT`, `CLINICAL_NOTES`, `CONSULTATION`, etc.) with strict cross-category isolation (e.g., `PET` never leaks into `Clinical Notes`, `Lab Reports`, or `Medical`; `Dental` and `Vision` never leak into `Medical`).
  - Updated `lib/features/medical_records/medical_records_timeline_screen.dart`:
    - Added `'PET'` to `_categories`.
    - Removed `DentalRecordsScreen`/`VisionRecordsScreen` `Navigator.pushNamed` overrides and `MockData.patients.first` references in `_buildFilterChips`, so every chip filters `_liveRecords` in-place.
    - Updated `_getFilteredRecords` to use `RecordCategoryMapper.matchesCategory(...)`.
    - Updated `_loadLiveRecords()` to paginate across all pages (`page = 1..20`, `limit: 50`, deduplicating by `id`).
    - Removed unused `_isNavigating` field and unused `api_models.dart` import.

### B. Prior Task 020 Fixes Verified in Workspace
- `lib/features/appointments/reschedule_appointment_screen.dart`: Uses live `AppointmentService().getMyScheduleSlots` (no hardcoded `_defaultClinicSlots` or `October 2026`).
- `lib/features/medical_records/medical_document_viewer_screen.dart`: Hardcoded `MEDCOR CLINICAL LABS` / `Eliza R. Vance` mock content removed.
- `lib/features/medical_records/medical_record_details_screen.dart`: Hardcoded AI Insights (`LDL Trend`, `Critical Values`, `Medication Match`), `Lipid Panel`, `2 Pages • PDF • 1.2 MB`, and `Increase Atorvastatin...` removed.
- `lib/features/patients/patient_profile_screen.dart`: Passes `arguments: patient` to `AppRoutes.medicalRecords`, renders all `_insuranceCards`, passes `Authorization: Bearer` headers to `Image.network` for insurance card previews (front & back), masks policy numbers (`••••XXXX`), and falls back to top-level prescription fields when `items` is absent.

### C. Doctor Web Prescription Payload Fix (`COMPLETED AND VERIFIED`)
- **Root Cause:** `doctor_web/src/services/prescriptionService.ts` (`createPrescription` and `createElectronicPrescription`) sent `{ diagnosisCode, items: [{ drugName, dosage, form, route, frequency, durationDays, instructions }] }` to `POST /api/v1/doctors/patients/:patientProfileId/prescriptions`, which validates against `CreateDoctorPrescriptionDto` (`title`, `medications: [{ name, dosage, frequency, duration, instructions? }]`, `diagnosis`, `notes`, `facilityName`, `pickupReminderEnabled`, `pickupReminderHours`) with `forbidNonWhitelisted: true`.
- **Fix Implemented:**
  - Updated `doctor_web/src/services/prescriptionService.ts` to send the exact `CreateDoctorPrescriptionDto` contract (`title`, `medications`, `diagnosis`, `notes`, `facilityName`, `pickupReminderEnabled`, `pickupReminderHours`).
  - Rebuilt and restarted `careid-integration-doctor-web` (`http://localhost:5173`) without touching DB volumes.
  - Updated `CAREID_doctor_app/lib/features/patients/patient_profile_screen.dart` to read `medications` or `items`, fall back to `title`/`description`/`notes` when `medications` is empty in backend responses, and display clinician/date/status.
- **Verification:**
  - `doctor_web`: `npx tsc --noEmit` passed (0 errors); live browser test at `http://localhost:5173` created `"Prescription for Synthetic Browser Test"` for synthetic patient `11111111-0000-0000-0000-000000000771` (`HTTP 201 Created`, `id: c12d8db6-ddae-4e35-adfd-d08387b06da4`, zero 4xx/5xx or console errors; screenshot `browser_evidence/389f90b2-f001-4b43-a0f8-bd0694ae97a8/final_step_24.png`).
  - Backend Jest (`npx jest prescription --no-coverage`): **4/4 suites, 50/50 tests passed**.
  - Insurance attachment endpoint (`/api/v1/attachments/file/...`): **200 OK** (`263920` bytes) with Bearer token, **401** without token.

### D. Prescription History Hardcoded Data Removal (`COMPLETED AND VERIFIED`)
- **Finding on `"test 20ml"`:** Verified via `GET /api/v1/doctors/patients/fe398232-7c19-49af-adc0-ec26d71d8aec/prescriptions` that `"test 20ml"` (`Once daily`, `30 days`, `UPLOADED`, `id: 298a742c-7142-47c6-8e8c-8d86f6f3bf56`, `createdAt: 2026-12-01T17:48:10.249Z`, `prescribedBy: Dr. doctor test`) is a **real persisted prescription** in the integration database, not hardcoded.
- **Hardcoded Data Removed from `lib/features/prescriptions/prescription_history_screen.dart`:**
  - Removed `import '../../data/mock_data.dart';` and `_buildInitialRecords()` containing hardcoded `Lisinopril 10mg` (`Sep 12, 2023`, `Dr. Sarah Jenkins (Cardiology)`), `Amoxicillin 500mg` (`Jul 05, 2023`, `Dr. Mark Owen (Primary Care)`), and `...MockData.prescriptions`.
  - Fixed `ModalRoute.of(context)?.settings.arguments` being called inside `initState()` (moved to `didChangeDependencies()`).
  - Updated `_loadLivePrescriptions()` to paginate all pages (`page = 1..20`, `limit: 50`), read `medications` or `items`, map `UPLOADED`/`VERIFIED`/`ACTIVE` to `'Active'`, read `prescribedBy`/`doctorName`/`reportDate`, show `"No prescriptions found."` when empty, and display real API error + `Retry` button on failure.
- **Regression Test:** `test/prescription_history_regression_test.dart` (2/2 passed; 16/16 total recovery tests passed).

### E. Real Prescription Preview & 4 Document Actions + Finalize (`COMPLETED AND VERIFIED` on Backend/Tests; `NOT VERIFIED` on Physical Device UI)
- **Root Cause:** `prescription_history_screen.dart` `"View Details"` passed hardcoded `{'hospitalName': 'Metro General\nHospital', 'patientName': 'John Doe', 'doctorNameHeader': 'Dr. Sarah\nJenkins'}` without `prescriptionId`, and `prescription_preview_screen.dart` defaulted to hardcoded `John Doe`, `Dr. Sarah Jenkins`, `Lisinopril 10mg`, `Metformin 500mg`, fake `S. Jenkins` signature, and SnackBar-only action stubs.
- **Fixes Implemented:**
  - `prescription_history_screen.dart`: Now passes `{'prescriptionId': ..., 'patientProfileId': ...}` to `AppRoutes.prescriptionPreview`.
  - `prescription_preview_screen.dart`: Converted to stateful screen fetching `GET /api/v1/prescriptions/:id`, `DoctorService().getPatientById(...)`, and `DoctorService().getMyProfile()`, with loading/error/Retry states and zero hardcoded `John Doe` / `Lisinopril` / `Metformin` / fake signature data.
  - **Share PDF:** Downloads real `%PDF-1.4` bytes from `GET /api/v1/prescriptions/:id/export?format=PDF` (`200 OK`, `2399` bytes verified) and invokes `Printing.sharePdf(...)` (Android native share sheet).
  - **Print:** Downloads real PDF bytes and invokes `Printing.layoutPdf(...)` (Android system print / Save as PDF).
  - **Send to Patient:** Calls `POST /api/v1/prescriptions/:id/send-to-patient` (idempotent `Notification` + `NotificationAuditLog`; verified `SEND1_ALREADY=False`, `SEND2_ALREADY=True`, `notificationId: a36b1667-b4af-4f1f-9b2c-007b8f31f184`).
  - **Save to Records:** Calls `POST /api/v1/prescriptions/:id/save-to-records` (duplicate-safe `MedicalRecord`; verified `SAVE1_ALREADY=False`, `SAVE2_ALREADY=True`, `medicalRecordId: bffb2afc-5f30-449c-a5c7-22245f79db42`, `SAVED_IN_RECORDS=True`).
  - **Finalize & Sign:** Calls `POST /api/v1/prescriptions/:id/finalize` (sets `status: VERIFIED`, `verificationStatus: VERIFIED`, and blocks subsequent edits with `400 Bad Request`).
- **Regression Tests:** `test/prescription_preview_regression_test.dart` (2/2 passed; **18/18** total recovery tests passed; `flutter analyze` **0 issues** on all 5 modified/added files).

### F. Medical Record Navigation & Original Document Viewer (`COMPLETED AND VERIFIED` on Backend/Tests; `NOT VERIFIED` on Physical Device UI)
- **Root Causes Found & Fixed:**
  1. `patient_profile_screen.dart` (`_buildRecordsTabContent`): Tapping a record card navigated to `AppRoutes.medicalRecords` (entire timeline) instead of `AppRoutes.medicalRecordDetails` with that specific `MedicalRecordItem`. Fixed to pass the exact selected `MedicalRecordItem` (`id`, `patientId`, `patientName`, `documentUrl`, `mimeType`, `originalFileName`, `fileSize`).
  2. `medical_record_details_screen.dart`: Removed the hardcoded 6-bar fake chart (`_buildChartBar`) and `MockData.records.first` fallback; now renders the real uploaded image with `Authorization: Bearer` headers or PDF document card.
  3. `medical_document_viewer_screen.dart`: Removed hardcoded `'Patient: Doe, John\n• Added Today'`, `MockData.records[0]` fallback, and hardcoded `medical_doc_lab_report.png` fallback; now displays real `patientName` + `date`, passes `Authorization: Bearer` headers to `Image.network` (with loading + Retry), and downloads authorized PDF bytes to render real PDF pages via `PdfPreview`.
- **Attachment API & SHA256 Evidence:**
  - Record `7726bd1a-aced-4d71-96f9-62d76a6042cc` (`biswaswagat` `LAB_REPORT`) attachment `e8aa52e9-4782-46e5-9629-3bb6e2c45c5c`:
    - `GET /api/v1/attachments/file/att-fe398232-7c19-49af-adc0-ec26d71d8aec-1796125165225-scaled_630733b9-961c-400a-8890-55f70b6f9e8b5900851489577588008.jpg`
    - With Bearer token: `200 OK`, `354884` bytes, `SHA256: 4d28bf87719453e3e47ed44f36cc241182b0a5d7b807f4b4533e013e01d586f1` (exact match to DB `checksum`).
    - Without token: `401 Unauthorized`.
- **Regression Tests:** `test/medical_document_recovery_regression_test.dart` (4/4 passed; **22/22** total recovery tests passed; `flutter analyze` **0 errors** across all 6 modified/added files).

### G. Patient Profile Photo Consistency (`FIXED AND VERIFIED` on Backend/Tests; `FIXED BUT DEVICE VERIFICATION PENDING` on Redmi 8A)
- **Root Cause:**
  1. `biswaswagat` (`fe398232-7c19-49af-adc0-ec26d71d8aec`) has a real uploaded PNG photo (`/api/v1/patients/me/photo/file/patient-fe398232-7c19-49af-adc0-ec26d71d8aec-1796120336309-f7d535a7.png`) that returns `200 OK` (`337756` bytes) WITH `Authorization: Bearer` and `401 Unauthorized` WITHOUT it.
  2. `PatientAvatarHelper.buildAvatar`, `patient_summary_screen.dart`, and `patient_profile_screen.dart` called `Image.network` without `Authorization: Bearer` headers, causing 401 fallbacks to initials/generic icons. Meanwhile, `appointments_overview_screen.dart` hardcoded `avatarAsset: 'assets/images/patient_sterling.png'` on every live backend appointment.
- **Fix:** Centralized URL resolution (`PatientAvatarHelper.resolvePhotoUrl`, rejecting `assets/...`) and authenticated `Image.network(..., headers: {'Authorization': 'Bearer ...'})` in `lib/core/widgets/patient_avatar_helper.dart`, and wired `patient_directory_screen.dart`, `patient_summary_screen.dart`, `patient_profile_screen.dart`, and `appointments_overview_screen.dart` to use it.

### H. Clinical Appointments Overview (`FIXED AND VERIFIED` on Backend/Tests; `FIXED BUT DEVICE VERIFICATION PENDING` on Redmi 8A)
- **Root Cause:** `appointments_overview_screen.dart` initialized `_statusTabs` to hardcoded `[4, 12, 2]`, populated `_initAppointmentData()` with hardcoded `Robert J. Sterling` / `Eleanor Pena` / `Arthur Miller` / `MockData.appointments`, hardcoded `patient_sterling.png` on live items, and swallowed API errors.
- **Fix:** Removed `_initAppointmentData()` and `MockData` import, initialized counts to `0`, added full pagination (`limit: 50`), authoritative status classification (`COMPLETED`, `CANCELLED`/`NO_SHOW`, `Upcoming`), real patient photo resolution, and explicit error + `Retry` state.
- **Regression Tests:** `test/patient_photo_and_appointments_regression_test.dart` (2/2 passed; **24/24** total recovery tests passed; `flutter analyze` **0 errors**).

### I. Master Recovery 025 Audit Table

| Issue | Root Cause | Files Changed | API Verified | Automated Tests | Redmi 8A Verified | Status |
| --- | --- | --- | --- | --- | --- | --- |
| 1. Clinical Appointments Counts | `Dr. doctor test` (`034f0173-0787-47fd-862a-faec568ab2aa`) genuinely has `7 SCHEDULED` and `1 COMPLETED` in DB; old fallback `[4, 12, 2]` + `MockData` removed | `appointments_overview_screen.dart` | Postgres + `GET /appointments` | 28/28 pass | Pending manual check | `IMPLEMENTED, DEVICE VERIFICATION PENDING` |
| 2. Patient Profile Photo | `Image.network` lacked `Authorization: Bearer` headers; `appointments_overview_screen.dart` hardcoded `patient_sterling.png` | `patient_avatar_helper.dart`, `patient_directory_screen.dart`, `patient_summary_screen.dart`, `patient_profile_screen.dart`, `appointments_overview_screen.dart` | `200 OK` (`337756` bytes) w/ Bearer, `401` w/o | 28/28 pass | Pending manual check | `IMPLEMENTED, DEVICE VERIFICATION PENDING` |
| 3. Doctor Profile Photo Consistency | Screens hardcoded `doctor_vance_avatar.png`, `doctor_profile_avatar_topbar.png`, `doctor_profile_hero.png` | `doctor_avatar_widget.dart`, `api_models.dart`, `doctor_dashboard_screen.dart`, `doctor_profile_screen.dart`, `patient_directory_screen.dart`, `appointments_overview_screen.dart` | `GET /doctors/me` | 28/28 pass | Pending manual check | `IMPLEMENTED, DEVICE VERIFICATION PENDING` |
| 4. Critical Notifications Fake Data | `_initializeNotifications()` seeded `Robert J. Sterling`, `Jane Doe`, `Eleanor Pena` and merged with live results | `doctor_notification_center_screen.dart` | `GET /notifications` | 28/28 pass | Pending manual check | `IMPLEMENTED, DEVICE VERIFICATION PENDING` |
| 5. Scan QR Camera Permission | `app_bottom_nav.dart` pushed `cameraPermission` unconditionally; `camera_permission_screen.dart` never checked/requested Android runtime `CAMERA` permission | `MainActivity.kt`, `app_bottom_nav.dart`, `camera_permission_screen.dart` | Android `MethodChannel` | 28/28 pass | Pending manual check | `IMPLEMENTED, DEVICE VERIFICATION PENDING` |
| 6. Professional Credentials Fake Data | Defaulted to `AM774219`, `12 Credits YTD`, `ABIM Certified`, `No Flags Found`, `1982736450`, `XX-XXX8842`, `Oct 24, 2024`, and `isVerified: true` | `professional_credentials_screen.dart` | `GET /doctors/me` | 28/28 pass | Pending manual check | `IMPLEMENTED, DEVICE VERIFICATION PENDING` |
| 7. Home Dashboard Real Data | Verified `_referralsCount`, `_criticalCount`, and live queue derive from live APIs (`MockData` unused) | `doctor_dashboard_screen.dart` | `GET /notifications`, `GET /referrals`, `GET /appointments` | 28/28 pass | Pending manual check | `IMPLEMENTED, DEVICE VERIFICATION PENDING` |
| 8. Automated ADB Tap-Through | MIUI enforces `INJECT_EVENTS` permission | — | — | — | Blocked on device | `BLOCKED` |

---

## 2. Verification Results

### Pre-Build Gate (`COMPLETED AND VERIFIED`)
1. **Static Analysis (`flutter analyze`):**
   - Full project: 0 errors (32 pre-existing warnings/info items outside modified files).
   - Modified/added files (`lib/features/medical_records/medical_records_timeline_screen.dart`, `lib/core/utils/record_category_mapper.dart`, `test/record_category_mapper_test.dart`): **0 issues found**.
2. **Unit Tests (`flutter test`):**
   - `test/record_category_mapper_test.dart`: **7/7 passed** (All Records, Dental, Vision, PET isolation, Lab Reports, Medical, Clinical Notes).
   - `test/real_data_fix_020_test.dart`: **2/2 passed** (`RecordViewHistoryService`, `PatientAvatarHelper.calculateAge`).
   - `test/patient_age_helper_test.dart`: **3/3 passed**.
   - **Total:** **12/12 passed**.
3. **Live Integration Backend Verification (Patient `biswaswagat`, UUID `fe398232-7c19-49af-adc0-ec26d71d8aec`):**
   - `GET /api/v1/doctors/patients/fe398232-7c19-49af-adc0-ec26d71d8aec/medical-records?page=1&limit=50` -> `200 OK`, 17 persisted records (`LAB_REPORT: 7`, `DENTAL: 5`, `GENERAL_MEDICAL: 3`, `VISION: 2`).
   - `GET /api/v1/doctors/patients/fe398232-7c19-49af-adc0-ec26d71d8aec/prescriptions` -> `200 OK`, 0 prescriptions.
   - `GET /api/v1/patients/fe398232-7c19-49af-adc0-ec26d71d8aec/insurance-cards` -> `200 OK`, 3 cards (`MEDICARE`, `Emergency Response Team`, `MEDI`).
   - `GET /api/v1/schedules/me/slots` -> `200 OK`, 3 `BOOKED` slots in `America/New_York`, 0 `AVAILABLE`.

### Build & Device Installation (`COMPLETED AND VERIFIED`)
- `flutter build apk --debug` succeeded (`51.3s`).
- `adb -s efe59a450606 reverse tcp:3001 tcp:3001` configured.
- `adb -s efe59a450606 install -r build\app\outputs\flutter-apk\app-debug.apk` succeeded (`Performing Streamed Install -> Success`).

### Physical Device UI Walkthrough (`PARTIALLY VERIFIED` / `BLOCKED` for automated tap-through)
- **Verified on Redmi 8A (`efe59a450606`):**
  - `adb -s efe59a450606 reverse tcp:3001 tcp:3001` active (`UsbFfs tcp:3001 tcp:3001`).
  - `com.careid.doctor` installed and launched; screenshot captured at `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\redmi_launch_021.png` showing `Patient Profile` for `biswaswagat` (`CR-+919348574792`, `25 Years`, `Male`, `AB+ Positive`) and `Prescriptions` tab displaying `No active prescriptions recorded.` (matching backend `0` prescriptions).
- **Blocked Automated Interaction:**
  - `adb -s efe59a450606 shell input tap 615 755` failed with:
    `java.lang.SecurityException: Injecting to another application requires INJECT_EVENTS permission`
  - MIUI requires enabling **USB debugging (Security settings)** in Developer Options before ADB can inject touch events. Until enabled (or tapped manually on the Redmi 8A), automated interactive walkthrough of `Insurance`, `View Health Records` category chips (`All Records`, `Medical`, `Dental`, `Vision`, `PET`, `Clinical Notes`, `Lab Reports`), `Schedule`, `Reschedule`, and `Doctor Profile` is **BLOCKED**.

### Legacy Figma Widget Tests Note
- `schedule_slots_screen_test.dart`, `record_category_mapper_test.dart`, `real_data_fix_020_test.dart`, and `patient_age_helper_test.dart` all pass.
- Legacy Figma verification tests (`medical_records_timeline_test.dart`, `medical_record_details_test.dart`, `doctor_profile_test.dart`) fail where they assert removed mock strings (e.g. `"2 Pages • PDF • 1.2 MB"`, `"Facility"`, `DentalRecordsScreen` navigation).

---

## 3. 2026-12-02 Update — Credential Upload, Date-wise Appointments & Schedule Patient Photo

**Latest APK Path:** `D:\careid\CAREID_doctor_app\build\app\outputs\flutter-apk\app-debug.apk`  
**Latest APK SHA256:** `76E5F9E1E6762AFB9C5F11ECD48072FDF247AA9A5946A343C7AECA0FD2D58D8B`  
**Latest Launch Screenshot:** `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\redmi_launch_026.png`

### Fixes Implemented
1. **Professional Credential Upload (`IMPLEMENTED BUT NOT VERIFIED` on physical UI / `COMPLETED AND VERIFIED` at API & widget test layer):**
   - **Backend:** Added `POST /api/v1/doctors/:id/documents/upload` and `GET /api/v1/doctors/:id/documents/:docId/file` in `backend/src/modules/doctor/presentation/controllers/doctor.controller.ts`, `backend/src/modules/doctor/application/use-cases/doctor.service.ts`, and `backend/src/modules/doctor/presentation/dto/doctor-response.dto.ts`. Enforces PDF/JPG/JPEG/PNG magic-byte validation, stores `DoctorDocument` with `verificationStatus: 'PENDING'`, and serves uploaded files with ownership checks.
   - **Android & Flutter:** Added native `com.careid.doctor/file_picker` (`ACTION_OPEN_DOCUMENT`) in `android/app/src/main/kotlin/com/careid/doctor/MainActivity.kt`, `DoctorService.uploadCredentialDocument` in `lib/data/services/careid_api_services.dart`, `DoctorDocumentItem` file metadata in `lib/data/models/api_models.dart`, and updated `lib/features/profile_settings/professional_credentials_screen.dart` to remove `'Credential upload portal initiated!'` and hardcoded `'Verification Status: Full Access Approved'`, display `Submitted Documents` with real review statuses (`Pending Review`, `Verified`, `Rejected`), and upload selected files.
2. **Date-wise Appointment Filtering (`IMPLEMENTED BUT NOT VERIFIED` on physical UI / `COMPLETED AND VERIFIED` at source test layer):**
   - **Fix:** Removed `final baseList = dateFiltered.isNotEmpty ? dateFiltered : items.toList();` in `lib/features/appointments/appointments_overview_screen.dart` (replaced with `final baseList = dateFiltered;`) and updated empty-state text to `'No appointments scheduled for this date.'`.
3. **Patient Profile Photo in Schedule (`COMPLETED AND VERIFIED` at API layer / `IMPLEMENTED BUT NOT VERIFIED` on physical UI):**
   - **Backend:** Added `photoUrl` and `photoKey` selection in `backend/src/modules/appointment/infrastructure/database/appointment.repository.ts`, `photoUrl` on `PatientSummaryDto` in `backend/src/modules/appointment/presentation/dto/appointment.dto.ts`, and `photoUrl: pat.photoUrl || undefined` in `backend/src/modules/appointment/infrastructure/mappers/appointment.mapper.ts`.

### Verification Evidence (2026-12-02)
- **`flutter analyze` (5 modified Dart files):** 0 errors (2 pre-existing unused-element warnings in `appointments_overview_screen.dart`).
- **`flutter test` (8 regression suites):** **24/24 passed** (`record_category_mapper_test.dart`, `prescription_history_regression_test.dart`, `prescription_preview_regression_test.dart`, `medical_document_recovery_regression_test.dart`, `master_recovery_025_regression_test.dart`, `patient_photo_and_appointments_regression_test.dart`, `appointments_date_filter_test.dart`, `professional_credentials_screen_test.dart`).
- **Backend Build & Jest:** `npm run build` passed (0 errors); `npx jest src/modules/doctor/tests/doctor.service.spec.ts --runInBand` passed **42/42**.
- **Live Integration API (`http://localhost:3001/api/v1`):**
  - `GET /api/v1/appointments?limit=10`: Confirmed `patient.photoUrl` populated (`/api/v1/patients/me/photo/file/patient-fe398232-7c19-49af-adc0-ec26d71d8aec-1796120336309-f7d535a7.png`) for `biswaswagat`.
  - `POST /api/v1/doctors/034f0173-0787-47fd-862a-faec568ab2aa/documents/upload` + `GET /documents` + `GET /documents/:docId/file`: Returned `201 Created` (`verificationStatus: PENDING`), listed in `GET /documents`, and served `200 OK` (`image/png`). Synthetic test row cleaned up (`DELETE 1`).
- **Redmi 8A Install & Launch:** `adb -s efe59a450606 install -r build\app\outputs\flutter-apk\app-debug.apk` succeeded and `com.careid.doctor` launched (`redmi_launch_026.png`). Automated tap-through remains **BLOCKED** by MIUI `SecurityException: Injecting to another application requires INJECT_EVENTS permission`.
