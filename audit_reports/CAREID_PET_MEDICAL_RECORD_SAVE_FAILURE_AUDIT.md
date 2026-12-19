# CareID — Pet Medical Record Save Failure Audit

**Date:** 2026-12-18  
**Mode:** READ-ONLY AUDIT (No code, database, configuration, or production infrastructure modified)  
**Scope:** CareID Patient App (`D:\careid\CAREID_patient_app`) & CareID Backend (`D:\careid\backend`)  
**Reported Error:** `Failed to save record: property petId should not exist`

---

## A. Root Cause Summary

1. **Two-Step Save Sequence in Patient App:**  
   In `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\choose_record_category_page.dart` (`_handleConfirmAndSave`, lines `313–368`), when `ocrJobId != null && ocrJobId.isNotEmpty`, the Patient App executes **two sequential API calls**:
   - **Call 1 (`POST /api/v1/ocr/jobs/:ocrJobId/reevaluate-subject`):**  
     Sent at lines `317–334` with `confirmSave: true`, `recipientType: 'PET'`, `petId: petId`, `category`, `subCategory`, `title`, `serviceDate`, `providerName`, `facilityName`, and `clinicalNotes`.  
     In the backend, `OCRService.reevaluateJobSubject` (`D:\careid\backend\src\modules\ocr\application\use-cases\ocr.service.ts:1120–1289`) validates pet ownership (`pet.ownerUserId !== params.userId`), and `OCRRepository.confirmPatientOcrRecordTransaction` (`D:\careid\backend\src\modules\ocr\infrastructure\database\ocr.repository.ts:1568–1750`) atomically creates/updates the canonical `MedicalRecord` with `petId: resolvedPetId` (`line 1719`), links `MedicalAttachment.medicalRecordId`, and returns `publishedMedicalRecordId` / `medicalRecordId`.
   - **Call 2 (`PUT /api/v1/records/:canonicalRecordId`):**  
     Immediately after `reevalRes` succeeds, `choose_record_category_page.dart:353–365` extracts `canonicalRecordId` from `reevalRes` and invokes `HealthRecordsService.instance.updateRecord(canonicalRecordId, ...)`, including `'petId': petId` (when `petId != null`) and `'familyMemberId': familyMemberId` (when `familyMemberId != null`).

2. **Backend Validation Rejection (`400 Bad Request`):**  
   `MedicalRecordController.updateRecord` (`D:\careid\backend\src\modules\medical-record\presentation\controllers\medical-record.controller.ts:191–196`) validates the body against `UpdateMedicalRecordDto` (`D:\careid\backend\src\modules\medical-record\presentation\dto\create-medical-record.dto.ts:281–325`) using the global `ValidationPipe` configured in `D:\careid\backend\src\main.ts:82–85` with `whitelist: true` and `forbidNonWhitelisted: true`.  
   Because `UpdateMedicalRecordDto` only defines `title`, `chiefComplaint`, `clinicalNotes`, `treatmentPlan`, `followUpInstructions`, `category`, `subCategory`, and `status` — and intentionally does **not** define `petId` or `familyMemberId` — NestJS's `ValidationPipe` rejects the request with HTTP `400`:  
   `"property petId should not exist"`.  
   The Patient App surfaces this in its error snackbar (`choose_record_category_page.dart`): `'Failed to save record: ${response.errorMessage ?? "Server error"}'`.

3. **Additional Findings:**
   - **Partial Side Effect Before Error:** Because Call 1 (`reevaluate-subject` with `confirmSave: true`) succeeds *before* Call 2 (`PUT /records/:id`) fails, a canonical `MedicalRecord` with `petId` is already persisted in PostgreSQL before the user sees the error snackbar. Re-tapping `Confirm & Save` hits the idempotent update branch in `confirmPatientOcrRecordTransaction` (avoiding duplicate record creation) and then fails again on `PUT /records/:id`.
   - **Same Defect for `FAMILY_MEMBER`:** `UpdateMedicalRecordDto` also omits `familyMemberId`, so the same `400` error (`property familyMemberId should not exist`) occurs when `choose_record_category_page.dart` sends `familyMemberId` in `updateRecord` after `reevaluate-subject`.
   - **Repository Scope:** `MedicalRecordRepository.updateRecord` (`D:\careid\backend\src\modules\medical-record\infrastructure\database\medical-record.repository.ts:348–368`) only writes `title`, `chiefComplaint`, `clinicalNotes`, `treatmentPlan`, `followUpInstructions`, and `status`; it does not write `petId`, `familyMemberId`, `category`, or `subCategory`.

---

## B. Request Contract Analysis

### 1. Patient App Endpoints & Payloads

| Flow | Client Method & File | Endpoint | Subject Fields Sent | Backend DTO / Status |
| :--- | :--- | :--- | :--- | :--- |
| **OCR Confirm & Save (Step 1)** | `choose_record_category_page.dart:317–334` | `POST /api/v1/ocr/jobs/:ocrJobId/reevaluate-subject` | `confirmSave: true`, `recipientType: 'PET'`, `petId`, `familyMemberId` | Handled by `OCRService.reevaluateJobSubject` -> **Succeeds** (validates pet ownership & persists `MedicalRecord.petId`). |
| **OCR Confirm & Save (Step 2 - Failing)** | `HealthRecordsService.updateRecord` (`health_records_service.dart`, called at `choose_record_category_page.dart:353–365`) | `PUT /api/v1/records/:canonicalRecordId` | `title`, `category`, `subCategory`, `chiefComplaint`, `clinicalNotes`, `familyMemberId` (if non-null), `petId` (if non-null) | `UpdateMedicalRecordDto` (`create-medical-record.dto.ts:281–325`) + global `ValidationPipe` (`whitelist: true, forbidNonWhitelisted: true` at `main.ts:82–85`) -> **Fails 400: `property petId should not exist`**. |
| **Direct Upload (Non-OCR Fallback)** | `HealthRecordsService.uploadRecordDirect` (`health_records_service.dart:872–890`) | `POST /api/v1/records/upload` | `recipientType: 'PET'`, `petId` | Supported (`CreateMedicalRecordDto` at `create-medical-record.dto.ts:182, 192` accepts `recipientType` and `petId`). |
| **Direct Create (Non-OCR Fallback)** | `HealthRecordsService.createRecord` (`health_records_service.dart:551–569`) | `POST /api/v1/records` | `recipientType: 'PET'`, `petId` | Supported (`CreateMedicalRecordDto` at `create-medical-record.dto.ts:182, 192` accepts `recipientType` and `petId`). |

---

## C. Existing Architecture Verification

1. **Database Schema (`D:\careid\backend\prisma\schema.prisma`):**
   - `MedicalRecord` (`line 1228`) already includes `petId String? @map("pet_id")` (`line 1232`), `pet Pet?` relation (`line 1249`), and `@@index([petId])` (`line 1262`).
   - `Pet` (`line 3903`) is linked to `ownerUserId`.
   - No database schema changes or migrations are required.

2. **Pet Endpoints (`pet.controller.ts`):**
   - Existing endpoints: `POST /pets`, `GET /pets`, `GET /pets/:id`, `POST /pets/:id/vaccinations`, `GET /pets/:id/vaccinations`.

3. **OCR & Record Persistence (`ocr.service.ts`, `ocr.repository.ts`):**
   - `OCRService.reevaluateJobSubject` (`ocr.service.ts:1165–1290`) enforces `pet.ownerUserId !== params.userId` before allowing `PET` assignment.
   - `OCRRepository.confirmPatientOcrRecordTransaction` (`ocr.repository.ts:1690–1750`) idempotently creates or updates `MedicalRecord` with `petId: options.petId ?? null`, `familyMemberId`, links `MedicalAttachment.medicalRecordId`, and updates `OCRJob`.

4. **Record Update Authorization (`medical-record.service.ts`):**
   - `MedicalRecordService.updateRecord` (`medical-record.service.ts:938–1010`) checks `record.patientProfileId !== profileId` and delegates to `MedicalRecordRepository.updateRecord` (`medical-record.repository.ts:348–375`).

5. **Targeted Backend Test Baseline (Executed Read-Only):**
   - Command:  
     `npx jest src/modules/ocr/tests/ocr-subject-auto-filing.spec.ts src/modules/medical-record/tests/pet-attachment-boundary.spec.ts src/modules/medical-record/tests/vet-isolation-and-cms.spec.ts`
   - Result: **3 test suites passed, 10/10 tests passed** (`60.41 s`).

---

## D. Recommended Minimal Fix

1. **Primary Fix — Patient App (`D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\choose_record_category_page.dart:353–368`):**
   - When `reevaluate-subject` (`confirmSave: true`) succeeds, it has already validated ownership and persisted `petId` / `familyMemberId`, `title`, `category`, `subCategory`, `clinicalNotes`, `serviceDate`, `providerName`, and `facilityName` on the canonical `MedicalRecord`.
   - **Skip the redundant `updateRecord` (`PUT /records/:canonicalRecordId`) call** after `reevalRes.isSuccess`, OR if `chiefComplaint` (`documentedDiagnosis`) still needs to be updated via `PUT /records/:id`, **omit immutable subject-ownership fields (`petId` and `familyMemberId`) from the `PUT /records/:id` payload** (or pass `documentedDiagnosis` directly in `reevaluate-subject` if supported).
   - Keep `petId` / `familyMemberId` / `recipientType` in `reevaluate-subject`, `createRecord` (`POST /records`), and `uploadRecordDirect` (`POST /records/upload`), where they are already supported and validated.

2. **Why NOT to Blindly Add `petId` to `UpdateMedicalRecordDto`:**
   - `MedicalRecordService.updateRecord` (`medical-record.service.ts:938–1010`) only validates `record.patientProfileId === profileId` and does **not** validate `pet.ownerUserId` or `familyMember.patientProfileId`, and `MedicalRecordRepository.updateRecord` (`medical-record.repository.ts:348–368`) intentionally does not write `petId` or `familyMemberId`.
   - Keeping `petId` and `familyMemberId` out of `UpdateMedicalRecordDto` preserves immutability of clinical subject ownership after record creation.

---

## E. Security & Subject Isolation Assessment

- **Clinical Subject Isolation (`SELF` vs `FAMILY_MEMBER` vs `PET`):**
  - `OCRService.reevaluateJobSubject` (`ocr.service.ts:1165–1290`) verifies `pet.ownerUserId === params.userId` before persisting `petId`.
  - `confirmPatientOcrRecordTransaction` (`ocr.repository.ts:1690–1750`) sets `petId` atomically alongside linking `MedicalAttachment.medicalRecordId`, preventing veterinary documents from leaking into `SELF` or `FAMILY_MEMBER` records.
- **No Auth/DTO Weakening:**
  - Leaving `ValidationPipe` (`whitelist: true, forbidNonWhitelisted: true`) and `UpdateMedicalRecordDto` intact avoids exposing arbitrary subject-reassignment vectors on `PUT /records/:id`.

---

## F. Verification & Test Plan (For Subsequent Implementation Phase)

1. **Patient App Verification:**
   - Verify `choose_record_category_page.dart` saves an OCR-processed `PET` record without invoking `PUT /records/:id` with `petId` (and similarly for `FAMILY_MEMBER` with `familyMemberId`).
   - Verify `flutter analyze` and relevant Patient App unit/widget tests pass.
   - Reproduce on physical Android device (`Records -> Upload Record -> Pet Record -> Medical Record -> OCR -> Choose Record Category & Save -> PET -> Select Pet -> Confirm & Save`) and confirm no `property petId should not exist` error occurs.
2. **Backend & Cross-Surface Verification:**
   - Confirm via API/UI that the saved `MedicalRecord` and its `MedicalAttachment` are linked to the selected `petId` and do not appear under `SELF` or `FAMILY_MEMBER`.
   - Re-run backend Jest suites: `ocr-subject-auto-filing.spec.ts`, `pet-attachment-boundary.spec.ts`, and `vet-isolation-and-cms.spec.ts`.

---

## G. Production Compatibility Notes

- **Backward Compatibility:** Skipping the redundant `PUT /records/:id` call (or omitting `petId`/`familyMemberId` from `PUT /records/:id`) in the Patient App is **100% compatible** with the currently deployed production backend at `https://careapi.vnvision.in/api/v1` without requiring any backend deployment, database migration, or downtime.
- **Idempotency:** Because `confirmPatientOcrRecordTransaction` handles already-published `OCRJob` records idempotently, any pet records that previously triggered the partial save before failing on `PUT /records/:id` will not create duplicates when re-confirmed.
