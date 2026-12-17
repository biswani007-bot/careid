# CareID Patient App — Medical Record Upload, Preview & OCR Display QA Report

**Date:** 2026-12-17  
**Environment:** Local Integration (`http://127.0.0.1:3001/api/v1`, `careid-integration-backend`, `careid-integration-postgres`)  
**Physical Device:** Android `0025565BN000479` (`com.example.care_id_doctor_app`)  
**Evidence Directory:** `D:\careid\audit_reports\evidence\patient_insurance_records_fix\`

---

## Requirement Status Summary

| # | Requirement | Status | Verification Summary |
|---|---|---|---|
| **1** | Fix Duplicate Medical Records & Idempotent Save | **PASS** | Verified via live API (`POST /ocr/jobs/:id/reevaluate-subject` with `confirmSave: true` called 3x -> 1 identical `publishedMedicalRecordId` `f34a4df7-6077-4eaf-8c00-06dc18d74f26`) and PostgreSQL (`1` `medical_records`, `1` `medical_attachments`, `1` `ocr_jobs` `COMPLETED`). |
| **2** | Show Actual Uploaded Document in Preview & Download | **PASS (Code + Widget + API)** | Removed synthetic `exportRecordsPdf` fallback from `AuthenticatedAttachmentPreview` when attachment exists; wired `attachmentId` on preview, fullscreen viewer, and download (`_downloadPdf` downloads original attachment when present); removed fake `Clinical_Record_Summary.pdf` placeholder in `RecordDetailData.fromBackendJson`. |
| **3** | Display Readable OCR-Extracted Text Below Attachments (No JSON) | **PASS** | Added `rawText` extraction in `GeminiOcrClient.extractHealthRecord`, persisted in `ocr_pages.raw_text` via `registerAiOcrJob`, exposed `ocrText` on `GET /records`, and rendered scrollable/selectable `Extracted Document Text` card below `Attachments` with `sanitizeOcrDisplayText` rejecting raw JSON. |
| **4** | Preview, Attachment & OCR Belong to Same Canonical Record + Isolation | **PASS** | Verified DB linkage (`medical_attachments.medical_record_id = medical_records.id`, `ocr_jobs.medical_attachment_id = medical_attachments.id`) and cross-patient isolation (`Patient B` -> `404` record, `403` OCR job, `404` attachment download-url). |
| **5** | Metadata Consistency (`GENERAL_MEDICAL`, dates, Care ID) | **PASS** | Added `humanReadableCategoryLabel` (`GENERAL_MEDICAL` -> `General Medical`), separated `Service Date` (`encounter_date`) from `Upload Date` (`createdAt`), and preserved patient Care ID fallback. |
| **6** | Backend & PostgreSQL Verification | **PASS** | Rebuilt `careid-integration-backend`, verified `ocr.service.spec.ts` (`5/5` passed) and PostgreSQL rows for `f34a4df7-6077-4eaf-8c00-06dc18d74f26`. |
| **7** | Physical Android E2E Walkthrough (`0025565BN000479`) | **BLOCKED (Incoming Call)** | APK (`USE_LOCAL_BACKEND=true`) installed cleanly and `Synthetic_Valor_Health_Record.pdf` pushed to `/sdcard/Download/`, but live file-picker interaction on `0025565BN000479` was paused when an incoming phone call (`Jay Kothari`) appeared on the device. |

---

## Root Cause of Duplicate Records

1. **Unlinked `REVIEW_REQUIRED` OCR Jobs + Separate `createRecord` Call:**
   - When `POST /ocr/health-record/extract` processed a document whose extracted `patientName` differed from the logged-in user (or had `confidence < 0.80`), `ocr_jobs.status` remained `REVIEW_REQUIRED` and `medical_attachments.medical_record_id` remained `NULL`.
   - `ChooseRecordCategoryPage` called `/ocr/jobs/:id/reevaluate-subject`, saw `publishedMedicalRecordId == null`, and fell back to `POST /records` (`createRecord`), creating a **second** `MedicalRecord` without linking the `medical_attachments` row or completing the `ocr_jobs` row.
   - `MedicalRecordsPage._mergeAndSortMedicalRecords` then saw an unlinked `REVIEW_REQUIRED` OCR job (`Awaiting Review`) alongside the newly created `MedicalRecord`, displaying **two** cards for one upload — and the `MedicalRecord` had 0 attachments, causing Record Details to fall back to the generated `CAREID CLINICAL MEDICAL RECORD` PDF.
2. **Fix Applied:**
   - Added idempotent `OCRRepository.confirmPatientOcrRecordTransaction` invoked when `confirmSave: true` is passed to `POST /ocr/jobs/:id/reevaluate-subject`.
   - Inside one PostgreSQL transaction, it checks `medical_attachments.medical_record_id`: if already linked, it updates that canonical record; otherwise it creates **one** canonical `MedicalRecord`, links `medical_attachments.medical_record_id`, sets `ocr_jobs.status = 'COMPLETED'`, and records an `oCRVerification` + audit log.

---

## Modified Files

### Backend (`D:\careid\backend`)
- `src/modules/ocr/infrastructure/clients/gemini-ocr.client.ts` — Added `rawText` field to `extractHealthRecord` prompt & response.
- `src/modules/ocr/presentation/controllers/ocr.controller.ts` — Passed `rawText` to `registerAiOcrJob`; extended `reevaluate-subject` DTO with `confirmSave` and record metadata.
- `src/modules/ocr/application/use-cases/ocr.service.ts` — Routed `confirmSave: true` through `confirmPatientOcrRecordTransaction`.
- `src/modules/ocr/infrastructure/database/ocr.repository.ts` — Implemented idempotent `confirmPatientOcrRecordTransaction` and human-readable formatting for `medication_*` / `lab_*` fields.
- `src/modules/medical-record/presentation/dto/medical-record-response.dto.ts` — Added `ocrJobId`, `ocrStatus`, `ocrText`.
- `src/modules/medical-record/infrastructure/database/medical-record.repository.ts` — Added `findOcrMetadataForAttachmentIds`.
- `src/modules/medical-record/application/use-cases/medical-record.service.ts` — Attached `ocrJobId`, `ocrStatus`, `ocrText` to `GET /records` and `GET /records/:id`.

### Patient App (`D:\careid\CAREID_patient_app`)
- `lib/features/records/presentation/pages/choose_record_category_page.dart` — Passed `confirmSave: true` to `/ocr/jobs/:id/reevaluate-subject` and removed duplicate `createRecord` fallback for OCR jobs.
- `lib/features/records/presentation/widgets/authenticated_attachment_preview.dart` — Removed `exportRecordsPdf` fallback when an attachment reference exists.
- `lib/features/records/presentation/models/record_detail_data.dart` — Added `ocrText`, `uploadedAt`, `humanReadableCategoryLabel`, `sanitizeOcrDisplayText`, and removed fake `Clinical_Record_Summary.pdf` attachment fallback.
- `lib/features/records/presentation/pages/dental_record_detail_page.dart` — Passed `attachmentId` to preview/download, routed `_downloadPdf` to original attachment when present, separated `Service Date` & `Upload Date`, and added `Extracted Document Text` card below `Attachments`.
- `test/record_duplicate_preview_ocr_test.dart` *(new)* — Regression tests for category labels, JSON rejection, attachment/OCR mapping, and `Extracted Document Text` UI.

---

## Automated Tests & Live Verification

- **Backend Jest (`npx jest src/modules/ocr/tests/ocr.service.spec.ts`):** `5/5` passed.
- **Flutter Regression Tests (`flutter test test/record_duplicate_preview_ocr_test.dart test/insurance_profile_records_fix_test.dart`):** `20/20` passed.
- **APK Build:** `flutter build apk --debug --dart-define=USE_LOCAL_BACKEND=true` succeeded and installed on `0025565BN000479`.
- **Live Backend + DB Verification (`Synthetic_Valor_Health_Record.pdf`):**
  - `POST /ocr/health-record/extract` (`200`, `jobId: 7964c274-1797-4f58-ab9b-711a18218ece`, `hasRawText: true`).
  - `confirmSave` x 3 -> all returned `200`, `status: COMPLETED`, `publishedMedicalRecordId: f34a4df7-6077-4eaf-8c00-06dc18d74f26`.
  - PostgreSQL row confirmed: `1` `medical_records`, `1` `medical_encounters` (`GENERAL_MEDICAL`, `2026-11-14 12:00:00`), `1` `medical_attachments` (`a2f93f37-58ba-4055-bb9f-d132d6ea1f90`, `Synthetic_Valor_Health_Record.pdf`), `1` `ocr_jobs` (`COMPLETED`), and `ocr_pages.raw_text` containing the readable transcript.
  - Cross-patient access by `Patient B` returned `404` (record), `403` (OCR job), `404` (attachment download-url).

---

## Safe, Auditable Remediation Plan for Existing Historical Duplicates

No existing clinical records were deleted. In `careid_integration_db`, account `PT-1797479713289` (`testin`) has historical unlinked `REVIEW_REQUIRED` OCR jobs (`ae44ef05-e4a0-477b-8795-59ac091ed56f`, `cc02c285-174e-4a16-b0cd-38d41080ce57`, `f50945fc-c1ca-44c4-a65d-1180852217e4`) created prior to this fix alongside `medical_records` (`76647b3a-5ac0-4dc0-8f14-7b3b8d9ec286`, `6b2b60e1-bc7b-40bb-a75e-577e20026bf6`).

**Recommended non-destructive SQL remediation (run inside a transaction after backup):**
1. Match each unlinked `ocr_jobs` row (`status = 'REVIEW_REQUIRED'`, `medical_attachments.medical_record_id IS NULL`) to its corresponding `medical_records` row created within ±15 seconds by the same `submitted_by` user and matching title.
2. Link `medical_attachments.medical_record_id = medical_records.id` and set `ocr_jobs.status = 'COMPLETED'`.
3. Insert an `ocr_audit_logs` entry (`action = 'HISTORICAL_DUPLICATE_LINKED'`) recording the linked `ocr_job_id`, `medical_attachment_id`, and `medical_record_id` without deleting any clinical record.
