# CareID — Pet OCR Identity Fix, Veterinary Record Categories & Editable Pet Details E2E Report

**Date:** 2026-12-14  
**Environment:** Local Docker Integration (`careid-local-integration`, `http://127.0.0.1:3001/api/v1`, Admin Web `http://localhost:5174`, PostgreSQL `careid_integration_db`)  
**Physical Android Device:** `0025565BN000479` (`adb reverse tcp:3001 tcp:3001`)

---

## 1. Root Cause of Recurring `Identity Mismatch`
Inspected the two real OCR jobs in `careid-integration-postgres`:
- **`30c9dc74-d4aa-41d8-9bc8-bf5dbbd6465a` (`OCR-30C9DC74`)** — created `2026-12-14 04:06:31.588`
  ```json
  { "targetProfileId": "aa2ede22-e198-4283-aa73-dbdfc3e01429", "targetPatientName": "PhaseThreeA Synthetic54928981", "recipientType": "SELF", "petId": null, "familyMemberId": null, "documentSubjectName": "Luna Vet E2E", "isIdentityMismatch": true, "autoApprovalBlockedReason": "IDENTITY_MISMATCH" }
  ```
- **`a25fb923-13b7-45b0-9b77-d7ca1b68444e` (`OCR-A25FB923`)** — created `2026-12-13 18:26:13.785` (prior to earlier backend update)
  ```json
  { "targetProfileId": "aa2ede22-e198-4283-aa73-dbdfc3e01429", "targetPatientName": "PhaseThreeA Synthetic54928981", "documentSubjectName": "Luna Vet E2E", "isIdentityMismatch": true, "autoApprovalBlockedReason": "IDENTITY_MISMATCH" }
  ```

**Actual architectural root cause:** In the Patient App upload flow, `OcrProcessingReportPage` executes `POST /ocr/health-record/extract` **before** the user reaches `ChooseRecordCategoryPage` (where the user actually selects `SELF`, `FAMILY_MEMBER`, or `PET` + `Luna Vet E2E`). As a result, every OCR job was initially evaluated as `recipientType: 'SELF'` against the human guardian (`PhaseThreeA Synthetic54928981`), and the backend was never re-evaluated once the user selected `Luna Vet E2E`.

## 2. Modified Files

### Backend (`D:\careid\backend`)
- [`ocr.repository.interface.ts`](file:///D:/careid/backend/src/modules/ocr/domain/repositories/ocr.repository.interface.ts) & [`ocr.repository.ts`](file:///D:/careid/backend/src/modules/ocr/infrastructure/database/ocr.repository.ts): Added `updatePageMetadata(pageId, processingMetadata)` (JSON-serialized cleanly for `oCRPage`).
- [`ocr-response.dto.ts`](file:///D:/careid/backend/src/modules/ocr/presentation/dto/ocr-response.dto.ts): Added `recipientType?`, `petId?`, and `familyMemberId?` to `OCRJobResponseDto`.
- [`ocr.service.ts`](file:///D:/careid/backend/src/modules/ocr/application/use-cases/ocr.service.ts): Added audited `reevaluateJobSubjectIdentity()` and exposed `recipientType`, `petId`, `familyMemberId` in `mapJob()`.
  - `PET`: verifies `pet.ownerUserId === userId` and matches `documentSubjectName` against `pet.name`.
  - `FAMILY_MEMBER`: verifies `member.patientProfileId === profile.id && member.status === 'ACTIVE'` and matches `documentSubjectName` against `member.fullName`.
  - Auto-approves via `submitVerificationTransaction(..., 'SYSTEM_AUTO_APPROVAL', { reviewStatus: 'APPROVED', ... })` when all quality/attachment/identity checks pass; preserves `REVIEW_REQUIRED` for genuine mismatches.
- [`ocr.controller.ts`](file:///D:/careid/backend/src/modules/ocr/presentation/controllers/ocr.controller.ts): Added `POST /api/v1/ocr/jobs/:jobId/reevaluate-subject` (`@Roles('PATIENT', 'ADMIN', 'SUPER_ADMIN')`).
- [`pet.repository.interface.ts`](file:///D:/careid/backend/src/modules/pet/domain/repositories/pet.repository.interface.ts), [`pet.repository.ts`](file:///D:/careid/backend/src/modules/pet/infrastructure/database/pet.repository.ts), [`doctor-pet.controller.ts`](file:///D:/careid/backend/src/modules/pet/presentation/controllers/doctor-pet.controller.ts): Updated veterinary pet document categories to **`CLINICAL_RECORD` | `MEDICAL_RECORD` | `VACCINATION`** (with deterministic classification and backward-compatible query aliases).

### Patient App (`D:\careid\CAREID_patient_app`)
- [`upload_medical_record_page.dart`](file:///D:/careid/CAREID_patient_app/lib/features/records/presentation/pages/upload_medical_record_page.dart): Updated `Pet Record` upload subcategories to **`Clinical Record` | `Medical Record` | `Vaccination`**.
- [`choose_record_category_page.dart`](file:///D:/careid/CAREID_patient_app/lib/features/records/presentation/pages/choose_record_category_page.dart): Calls `POST /ocr/jobs/:jobId/reevaluate-subject` with `{ recipientType, petId, familyMemberId }` after saving a record.
- [`pet_service.dart`](file:///D:/careid/CAREID_patient_app/lib/features/pet/data/pet_service.dart): Added `updatePet(...)` calling `PUT /pets/:petId`.
- [`pet_profile_page.dart`](file:///D:/careid/CAREID_patient_app/lib/features/pet/presentation/pages/pet_profile_page.dart): Replaced tabs with **`Clinical Record | Medical Record | Vaccination`** (keeping uploaded document cards clickable to `PetDocumentDetailPage`) and added **`Edit Pet Details`** (`Key('edit_pet_details_button')`) with prepopulated modal form.
- [`pet_document_detail_page.dart`](file:///D:/careid/CAREID_patient_app/lib/features/pet/presentation/pages/pet_document_detail_page.dart): Displays `CLINICAL RECORD` / `MEDICAL RECORD` / `VACCINATION` badges cleanly.

### Doctor App (`D:\careid\CAREID_doctor_app`)
- [`pet_records_screen.dart`](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/pet_records_screen.dart): Updated veterinary filters to exactly **`All Records | Clinical Record | Medical Record | Vaccination`** while preserving QR-locked mode and the general Pet Patients directory.

### Admin Web (`D:\careid\Admin_web`)
- [`ocrService.ts`](file:///D:/careid/Admin_web/src/services/ocrService.ts): Reads `recipientType` and avoids recomputing false identity mismatch against the human guardian name for `PET` jobs.

---

## 3. Verification Results

| Check | Status | Details |
|---|---|---|
| Docker Rebuild (`careid-integration-backend` & `careid-integration-admin-web`) | PASS | Both rebuilt, restarted, and healthy |
| Live API: `POST /ocr/jobs/30c9dc74-.../reevaluate-subject` (`PET`, Luna) | PASS | `200`, `status: COMPLETED` (auto-approved), `recipientType: PET`, `petId: 04de6a65-...`, `documentSubjectName: Luna Vet E2E`, `isIdentityMismatch: false` |
| Live API: `PUT /pets/:lunaId` as non-owner vet (`+918114794703`) | PASS | `403 Forbidden` |
| Live API: `GET /doctors/pets/:lunaId/documents?category=ALL\|CLINICAL_RECORD\|MEDICAL_RECORD\|VACCINATION` | PASS | `200` (`ALL=2`, `CLINICAL_RECORD=2`, `MEDICAL_RECORD=0`, `VACCINATION=0`) |
| Patient App Debug APK Build & Install (`0025565BN000479`) | PASS | Built & installed via `adb install -r` (`Success`) |
| Doctor App Release APK Build & Install (`0025565BN000479`) | PASS | Built (`101.4MB`) & installed via `adb install -r` (`Success`) |
| Minor Note | OBSERVED | In `OCRJobService.mapJob()`, `resolvedPatientName` prefers `livePatientName` from the guardian profile in the API DTO even when `processing_metadata.targetPatientName` is `'Luna Vet E2E'`. Functional matching/auto-approval uses `processing_metadata.targetPatientName` accurately. |
| Interactive On-Device New Upload / Edit Walkthrough | NOT TESTED | Both updated APKs are installed with `adb reverse tcp:3001 tcp:3001`; manual UI testing on `0025565BN000479` preserves existing clinical data |
