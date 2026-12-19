# CareID Doctor App — Insurance Badge Cleanup & Authorized Document Preview QA Report

**Date:** 2026-12-18  
**Project Root:** `D:\careid`  
**Doctor App:** `D:\careid\CAREID_doctor_app`  
**Backend:** `D:\careid\backend`  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Target Device:** `0025565BN000479`  

---

## 1. Root Cause

1. **Task 1 — `DRAFT` Badge on Patient Profile Insurance Cards:**
   - `PatientProfileScreen._buildSingleInsuranceCard` (`patient_profile_screen.dart:3516-3553`) unconditionally rendered the insurance `status` pill (`DRAFT`, `ACTIVE`, etc.) next to the provider name and masked policy number.
2. **Task 2 — Missing Original Document Preview in Appointment Details:**
   - `AppointmentDetailsScreen` (`appointment_details_screen.dart:1120-1142`) rendered each entry in **Pre-authorized Vault Records** as a static `ListTile` with no trailing preview action and no attachment resolution flow.
   - `DoctorPatientAccessService.getAuthorizedVaultRecordsForAppointment` (`doctor-patient-access.service.ts:699-709`) returns record metadata (`id`, `title`, `recordType`, `recordedAt`, `summary`, `attachmentCount`), while original attachments and signed/private download URLs are served by the existing authenticated endpoints:
     - `GET /api/v1/medical-records/:id/attachments`
     - `GET /api/v1/attachments/:id/download-url`
     - `GET /api/v1/attachments/file/:filename`

---

## 2. Modified Files

1. **[patient_profile_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/patients/patient_profile_screen.dart):**
   - Wrapped the insurance status pill in `if (status.trim().toUpperCase() != 'DRAFT')`, removing the visible `DRAFT` badge while preserving `provName`, masked `polNumber`, `Document OCR: Approved`, `View Card`, and natural row spacing. Database/API insurance status is untouched.
2. **[appointment_details_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/appointments/appointment_details_screen.dart):**
   - Added a trailing eye icon (`Icons.visibility_outlined`, `#006971`, key `vault_preview_btn_<recordId>`) and per-row loading spinner on each **Pre-authorized Vault Records** row.
   - Implemented `_previewVaultRecord(...)` to fetch attachments via `MedicalRecordService().getRecordAttachmentsStrict(recordId)`, prompt via a minimal bottom sheet (`_pickAttachment`) when multiple attachments exist, resolve the secure URL via `AttachmentService().getDownloadUrlStrict(selected.id)`, validate supported image/PDF formats, and push `AppRoutes.documentViewer` (`MedicalDocumentViewerScreen`) with `MedicalRecordItem`.
   - Added user-friendly `SnackBar` errors for missing attachments, `401`/`403` consent revocation/access denial, `404` unavailable documents, unsupported formats, and network failures without exposing raw exceptions, file paths, or tokens.
   - Wrapped `'Critical Clinical Alerts'` text (`line 835`) in `Expanded` to prevent a pre-existing `RenderFlex` overflow at `360dp`.
3. **[careid_api_services.dart](file:///D:/careid/CAREID_doctor_app/lib/data/services/careid_api_services.dart):**
   - Added `MedicalRecordService.getRecordAttachmentsStrict(recordId)` and `AttachmentService.getDownloadUrlStrict(id)` throwing `ApiException` with HTTP status code on failure while keeping `getRecordAttachments` and `getDownloadUrl` backward-compatible.
4. **[api_models.dart](file:///D:/careid/CAREID_doctor_app/lib/data/models/api_models.dart):**
   - Added `originalName` and `storageKey`/`storageUrl` fallbacks to `AttachmentModel.fromJson`.
5. **[medical_document_viewer_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/medical_document_viewer_screen.dart):**
   - Added `_authHeadersForUrl(docUrl)` so `Authorization: Bearer` headers are sent only to CareID backend URLs (not external presigned storage URLs) and replaced raw HTTP status exceptions with user-friendly error messages.
6. **[insurance_badge_and_vault_preview_test.dart](file:///D:/careid/CAREID_doctor_app/test/insurance_badge_and_vault_preview_test.dart) (New):**
   - Regression tests for `DRAFT` badge removal + `View Card`, image & PDF original preview + back navigation, empty attachments, `403` revoked consent, and `360dp`/`393dp`/`412dp` responsive layouts.

---

## 3. Backend Endpoint & Authorization Findings (No Backend Changes Required)

- **Production Compatibility:** All three endpoints are already present in `D:\careid\backend`:
  - `GET /api/v1/medical-records/:id/attachments` (`MedicalRecordService.getRecordAttachments`, `medical-record.service.ts:1644-1698`) enforces veterinarian/pet boundaries and calls `DoctorPatientAccessService.verifyAccess(userId, record.patientProfileId, upperRoles, { recordId: record.id, familyMemberId: record.familyMemberId ?? null })`.
  - `GET /api/v1/attachments/:id/download-url` (`MedicalRecordService.getAttachmentDownloadUrl`, `medical-record.service.ts:1845-1915`) calls `DoctorPatientAccessService.verifyAccess(..., { attachmentId: attachment.id, familyMemberId: attachment.familyMemberId ?? null })`.
  - `GET /api/v1/attachments/file/:filename` (`MedicalRecordService.serveAttachmentFile`, `medical-record.service.ts:1378+`) enforces authentication, virus-scan cleanliness (`CLEAN`), integrity checksum, and patient/subject authorization.
- **Result:** No backend code changes or production backend deployments were required for this task.

---

## 4. Test & Analysis Results

- **Modified-File Static Analysis (`flutter analyze` on the 5 modified files):**
  - `0` errors (`0` issues in `appointment_details_screen.dart`, `medical_document_viewer_screen.dart`, `api_models.dart`; `5` pre-existing infos/warnings in `careid_api_services.dart` and `patient_profile_screen.dart`).
- **Full `flutter analyze lib/`:**
  - Failed due to **6 pre-existing `undefined_method` errors** in unrelated uncommitted files (`doctor_registration_screen.dart:194,268`, `edit_doctor_profile_screen.dart:103,108`, `professional_credentials_screen.dart:997,1060`) referencing `DoctorService.uploadRegistrationDocument`, `uploadRegistrationPhoto`, `detectAllowedImageFormat`, `uploadDoctorPhoto`, and `fetchDocumentFileBytes`.
- **Doctor App Widget Tests (`flutter test test/insurance_badge_and_vault_preview_test.dart test/appointment_details_test.dart test/medical_document_viewer_test.dart`):**
  - **12/12 passed:**
    - `Patient Profile Insurance hides DRAFT badge and preserves provider, policy, OCR badge, and View Card`
    - `Appointment Details Pre-authorized Vault Records previews image/PDF originals and handles empty/403 states`
    - `Appointment Details Vault Records renders without overflow at 360dp, 393dp, and 412dp`
    - All existing tests in `appointment_details_test.dart` and `medical_document_viewer_test.dart`
- **Backend Authorization Tests (`npx jest src/modules/doctor/tests/doctor-patient-access.service.spec.ts src/modules/medical-record/tests/medical-record.service.spec.ts`):**
  - `doctor-patient-access.service.spec.ts`: **PASS** (`37 passed` across the 2 suites).
  - `medical-record.service.spec.ts`: 1 pre-existing test failure in `M1 Category Preservation & Access Hardening > uploadRecordWithFile` (`Veterinary clinical records require a valid petId association.`).

---

## 5. APK Build, Installation & Live Device Status (BLOCKED by Pre-Existing Unrelated Errors)

- **Build Command:** `flutter build apk --release --target-platform android-arm64 --dart-define=USE_LOCAL_BACKEND=false`
  - **Result:** **FAILED** during `compileFlutterBuildRelease` due to the 6 pre-existing `undefined_method` compile errors in `doctor_registration_screen.dart`, `edit_doctor_profile_screen.dart`, and `professional_credentials_screen.dart` (missing `DoctorService` methods from an earlier unrelated uncommitted change).
- **Device Installation & Live Verification:** **BLOCKED / PENDING** until those unrelated `DoctorService` compile errors in `CAREID_doctor_app` are resolved so the ARM64 release APK can build and be installed on `0025565BN000479`.
