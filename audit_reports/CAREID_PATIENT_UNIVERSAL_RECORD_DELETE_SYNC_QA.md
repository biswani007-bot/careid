# CareID — Patient Medical Records Consistency Fix QA Report

**Date:** 2026-12-18  
**Environment:** Local Integration (`http://localhost:3001/api/v1`) Verified | Production (`https://careapi.vnvision.in/api/v1`) Pending Backend Deployment Approval  
**Target Device:** `0025565BN000479` (`com.example.care_id_doctor_app`)

---

## 1. Root Causes Identified

1. **Missing Delete Icon on `Awaiting Review` / Pending OCR Cards:**
   - `RecordDetailData.fromOcrJobJson` sets `id: job['publishedMedicalRecordId']?.toString() ?? ''` and `ocrJobId: job['id']?.toString() ?? ''`.
   - `MedicalRecordsPage`, `DentalRecordsPage`, and `VisionRecordsPage` gated `onDelete` on `rec.id.isNotEmpty`, hiding `RecordCardDeleteButton` whenever `publishedMedicalRecordId` was empty.
   - Backend `OCRController` had no `DELETE /ocr/jobs/:id` endpoint (even though `PrismaOcrRepository.softDeleteJob` existed).

2. **Deleted Records Resurrected & Cross-Platform Desync:**
   - `MedicalRecordRepository.softDeleteRecord` and `softDeleteAttachment` set `isDeleted: true` only on `medical_records` (or `medical_attachments`), leaving linked `medical_attachments` and `ocr_jobs` active (`isDeleted: false`).
   - `PrismaOcrRepository.findJobsScoped` (`GET /ocr/jobs`) still returned OCR jobs via `{ submittedBy: userId }` even when the linked `MedicalAttachment` or `MedicalRecord` was soft-deleted, and `attachAttachmentMetadata` did not check `medicalRecord.isDeleted`.

3. **Unwanted Status Badges on Patient App Medical Records Cards:**
   - `MedicalRecordsPage._buildRecordArticle` rendered a second pill badge (`Approved`, `Completed`, `Awaiting Review`, `Clinician Verified`, `Patient Uploaded`, etc.) alongside the category badge (`GENERAL_MEDICAL`, `MEDICAL`, etc.).

4. **Local Deleted-ID Tombstone Risk (`careid_deleted_record_ids`):**
   - `HealthRecordsService` persisted `careid_deleted_record_ids` in `SharedPreferences` without scoping by user/patient, risking cross-account leakage and stale local hiding instead of relying on backend-authoritative soft deletion.

---

## 2. Modified Files

### Backend (`D:\careid\backend`)
- `src/modules/medical-record/infrastructure/database/medical-record.repository.ts`:
  - `softDeleteRecord(id)`: cascades `isDeleted: true, deletedAt` to linked `medicalAttachment` rows and `oCRJob` rows referencing those attachments.
  - `softDeleteAttachment(id)`: cascades `isDeleted: true, deletedAt` to `oCRJob` rows referencing `medicalAttachmentId: id`.
- `src/modules/ocr/domain/repositories/ocr.repository.interface.ts`:
  - Added optional `softDeleteJobCascade?(id: string): Promise<void>`.
- `src/modules/ocr/infrastructure/database/ocr.repository.ts`:
  - `attachAttachmentMetadata`: checks `medicalRecord: { select: { id: true, isDeleted: true } }` and suppresses `medicalRecordId` when `medicalRecord.isDeleted === true`.
  - `findJobsScoped` (`PATIENT`): excludes `deadAttachmentIds` (`isDeleted: true` or `medicalRecord.isDeleted: true`) in the Prisma `where` clause and via `filterJobsWithDeletedTargets`.
  - `softDeleteJobCascade(id)`: soft-deletes the `OCRJob`, its `MedicalAttachment`, and its linked `MedicalRecord` (when eligible).
- `src/modules/ocr/application/use-cases/ocr.service.ts`:
  - Added `softDeleteJob(id, caller)` with `validateJobAccess`, `ForbiddenException` guards for `ARCHIVED` / `isVerified === true` / `Prescribed by Doctor` records, cascade deletion, and `OCR_JOB_DELETED` audit logging.
- `src/modules/ocr/presentation/controllers/ocr.controller.ts`:
  - Added `@Delete('jobs/:id')` endpoint.
- `src/modules/ocr/tests/ocr.service.spec.ts`:
  - Added unit tests for `OCRJobService.softDeleteJob` (pending OCR cascade delete + verified record rejection).

### Patient App (`D:\careid\CAREID_patient_app`)
- `lib/features/records/data/health_records_service.dart`:
  - Removed persistent `careid_deleted_record_ids` tombstone storage; added `_clearLegacyTombstonesOnce()` to clean up legacy `careid_deleted_record_ids` keys on existing installations.
  - Scoped `_sessionDeletedRecordIds` / `_sessionDeletedOcrJobIds` to the active in-memory session and cleared them on `clearCache()`.
  - Added `deleteOcrJob(ocrJobId)` (`DELETE /ocr/jobs/:id`) and `deleteRecordOrOcrJob(RecordDetailData)` (rejects prescription/referral deletion cleanly with HTTP 403 instead of 404/false success; routes published records to `DELETE /records/:id` and unpublished OCR jobs to `DELETE /ocr/jobs/:id`).
- `lib/features/records/presentation/pages/medical_records_page.dart`:
  - Enabled `onDelete` on every card with a `MedicalRecord.id` or `ocrJobId`.
  - Updated `_handleDeleteRecord` to call `deleteRecordOrOcrJob`, refresh `DemoPatientProfileStore.loadDashboardFromBackend()` & `loadFromBackend()`, and reload `_loadRecords()`.
  - Strengthened `_mergeAndSortMedicalRecords` deduplication by `r.id`, `r.ocrJobId`, `publishedMedicalRecordId`, and `medicalAttachmentId`.
  - Removed the status badge pill from `_buildRecordArticle` while keeping the category badge (`GENERAL_MEDICAL`, etc.) and preserving all internal/backend status fields.
- `lib/features/records/presentation/pages/dental_records_page.dart` & `vision_records_page.dart`:
  - Updated `_handleDeleteRecord`, `_mergeAndSort`, and `onDelete` to support both `rec.id` and `rec.ocrJobId` and deduplicate by `id`, `ocrJobId`, `publishedMedicalRecordId`, and `medicalAttachmentId`.
- `test/records_management_fixes_test.dart`:
  - Added tests for `deleteRecordOrOcrJob` prescription rejection, `clearCache()` session-ID isolation, and `MedicalRecordsPage` delete icon visibility + hidden status badges with preserved category badge.

### Doctor Web (`D:\careid\doctor_web`) & Doctor App (`D:\careid\CAREID_doctor_app`)
- `doctor_web/src/services/patientService.ts`: Added defensive client-side filter `r.isDeleted !== true && status !== 'DELETED'` in `getPatientMedicalRecords`.
- `CAREID_doctor_app/lib/data/services/careid_api_services.dart`: Added defensive `r['isDeleted'] != true` filter in `getPatientMedicalRecords`.

---

## 3. Verification Results

### Automated Unit & Widget Tests
- **Backend (`npx jest src/modules/ocr/tests/ocr.service.spec.ts`):** `7/7` passed.
- **Backend (`npx jest src/modules/medical-record/tests/medical-record.service.spec.ts`):** All `softDeleteRecord` tests passed; 1 pre-existing unrelated failure in `M1 Category Preservation ... PET` (missing `petId`).
- **Backend Build (`npm run build`):** Passed (`0` errors).
- **Patient App (`flutter analyze lib/`):** `0` errors (`627` pre-existing warnings/infos).
- **Patient App (`flutter test test/records_management_fixes_test.dart test/record_delete_ui_test.dart test/api_constants_test.dart`):** `10/10` passed.
- **Doctor App (`flutter analyze lib/data/services/careid_api_services.dart`):** `0` errors (`2` pre-existing info/warnings).

### Live Local Integration Tests (`http://localhost:3001/api/v1` + `careid_integration_db`)
Executed `scratch/local_integration_test.js` using synthetic records & OCR jobs (cleaned up after test):
1. Seeded synthetic Patient A published record + OCR job, Patient A pending OCR job, Patient A clinically verified doctor record, and Patient B record + OCR job.
2. Confirmed initial visibility in `GET /records`, `GET /ocr/jobs`, `GET /doctors/patients/:id/medical-records`, and `GET /doctors/patients/:id/medical-records/timeline`.
3. Deleted Patient A's published record (`DELETE /records/:id` -> `200`): confirmed it disappeared from `GET /records`, `GET /ocr/jobs` (associated OCR job did not recreate it), Doctor `medical-records`, and Doctor `timeline`.
4. Deleted Patient A's pending OCR job (`DELETE /ocr/jobs/:id` -> `200`): confirmed it disappeared from `GET /ocr/jobs`.
5. Attempted Patient A deletion of clinically verified doctor record (`DELETE /records/:id` -> `403 Forbidden`): preserved.
6. Attempted unauthorized deletion of Patient B's record and OCR job (`403 Forbidden`): rejected, Patient B's record remained intact.
- Result: `ALL_LOCAL_INTEGRATION_TESTS_PASSED`.

---

## 4. Production Compatibility & Release APK Status (BLOCKED ON DEPLOYMENT APPROVAL)

- **Production Check (`https://careapi.vnvision.in/api/v1`):**
  - `DELETE https://careapi.vnvision.in/api/v1/ocr/jobs/00000000-0000-0000-0000-000000000000` returned **HTTP 404**.
  - Production backend does **not** yet have `DELETE /ocr/jobs/:id` or cascading soft-delete/OCR-job filtering.
- **Release APK Build & Device Install:**
  - **Deferred per Task 8 & Task 9** ("Production APK is built and installed only after production compatibility is confirmed" and "Do not deploy backend changes automatically").
  - Ready to deploy backend to production VPS (`careid-backend`), verify `DELETE /ocr/jobs/:id`, and then build & install `CareID_Patient_ARM64_Release.apk` on `0025565BN000479` once you approve backend deployment.
