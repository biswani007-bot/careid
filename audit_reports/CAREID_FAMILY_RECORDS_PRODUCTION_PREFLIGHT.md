# CareID — Family Medical Records Production Deployment Preflight

**Date:** 2026-12-19  
**Production VPS:** `161.97.89.183` (`/www/wwwroot/careid/backend`, PM2 `careid-backend`, `pid 195332`, `online`)  
**Production API Health:** `HTTP 200`  
**Mode:** **READ-ONLY PREFLIGHT — No production files or data modified**  
**Verdict:** **SAFE TO DEPLOY**

---

## 1. Exact File Requiring Deployment

Only **one** backend file differs between local and production:
- `src/modules/ocr/infrastructure/database/ocr.repository.ts` (`+18 / -10` lines inside `confirmPatientOcrRecordTransaction`)
- **Database Schema / Migrations Required:** **None**

### Exact Diff Summary
- Splits `rawCat` into explicit `explicitCat` (`options.category`) and `explicitSub` (`options.subCategory`).
- Maps explicit subcategory tokens (`LAB` → `LAB_REPORT`, `IMMUN`/`VACCIN` → `IMMUNIZATION`, `PRESCRIP`/`RX` → `PRESCRIPTION`).
- Preserves main category + subcategory precedence over OCR guesses (`docTypeUpper`, `extractedDocType`):
  - **Medical + Lab Report / Immunization / Prescription** → `LAB_REPORT` / `IMMUNIZATION` / `PRESCRIPTION`
  - **Dental + Lab Report / Immunization / Prescription** → `DENTAL_LAB_REPORT` / `DENTAL_IMMUNIZATION` / `DENTAL_PRESCRIPTION`
  - **Vision + Lab Report / Immunization / Prescription** → `VISION_LAB_REPORT` / `VISION_IMMUNIZATION` / `VISION_PRESCRIPTION`
  - **PET** → `PET` (preserved before generic subcategory checks)
  - Existing fallback behavior for records with no explicit category/subcategory remains intact.

---

## 2. Backward Compatibility & Ownership Isolation

- **Backward Compatibility:** Existing `medical_records` rows are untouched. Existing values (`GENERAL_MEDICAL`, `DENTAL`, `VISION`, `LAB_REPORT`, `IMMUNIZATION`, `PRESCRIPTION`, `PET`) continue matching unchanged in both backend queries and Patient App filters.
- **Family Member Ownership Isolation:** `OcrService.reevaluateJobSubjectIdentity` verifies `ownerProfileId === profile.id`, verifies `member.patientProfileId === expectedProfileId && member.status === 'ACTIVE'`, rejects specifying both `petId` and `familyMemberId`, and never falls back to `SELF`.
- **OCR Clinical Details Persistence:** `confirmPatientOcrRecordTransaction` persists `title`, `chiefComplaint`, `clinicalNotes`, `providerName`, `facilityName`, `encounterType`, and `encounterDate` on the canonical `MedicalRecord` / `MedicalEncounter`.

---

## 3. Record `DELETE` Endpoint Safety Audit

Audited `medical-record.controller.ts`, `medical-record.service.ts`, and `medical-record.repository.ts`:
- `DELETE /api/v1/records/:id` calls `softDeleteRecord(req.user.userId, id)` (**NOT** `hardDeleteRecord`).
- **Ownership Check:** Enforces `record.patientProfileId === profileId` (`ForbiddenException` on mismatch).
- **Clinical Protection:** Rejects deleting `ARCHIVED` records, `isVerified === true` records, or doctor-authored records (`sourceType === 'Prescribed by Doctor'`).
- **Soft-Delete Behavior:** Sets `isDeleted: true, deletedAt: now` on the `MedicalRecord`, linked `MedicalAttachment` rows, and linked `OCRJob` rows — **no physical file purge and no cascade delete** of unrelated records or family members.
- **Audit History:** Logs `action: 'SOFT_DELETED'` with `medicalRecordId` and `performedBy: userId`.
- `DELETE /api/v1/records/attachments/:id` likewise performs soft-delete only (`softDeleteAttachment`).
- **Clinical Data Preservation Risk:** **Low / Safe.**

---

## 4. Duplicate Records Investigation

- `confirmPatientOcrRecordTransaction` is **idempotent per `ocrJobId`**: if `attachment.medicalRecordId` already exists, it updates that canonical `MedicalRecord` and `MedicalEncounter` instead of inserting a new record.
- Repeated saves on the same OCR job cannot create duplicate records; `ReviewHealthRecordPage` also guards double-taps synchronously with `_isSaving`.
- Suspected historical duplicates (e.g., two separate `Short Medical Report` uploads) represent separate upload/OCR jobs or historical pre-fix saves and were **not** modified or deleted.

---

## 5. Test Results

- `npx jest src/modules/ocr/tests/ocr.service.spec.ts src/modules/medical-record/tests/medical-record.service.spec.ts`:
  - `ocr.service.spec.ts`: **PASS**
  - `medical-record.service.spec.ts`: **1 pre-existing unrelated failure** — `M1 Category Preservation & Access Hardening` (`PET` test case omits required `petId` validation introduced in `medical-record.service.ts:582`).
  - **Total:** `39 passed, 1 failed` (1/2 suites passed).
- Patient App Flutter (`family_management_records_fix_test.dart`, `family_shared_medical_records_ui_test.dart`, `record_delete_ui_test.dart`, `records_management_fixes_test.dart`): **20/20 passed**, `flutter analyze`: **0 errors**.

---

## 6. Production Backups & Database Baseline

- **Current Production DB Counts (`careid`):**
  - `total_records`: `257`
  - `family_records` (`family_member_id IS NOT NULL`): `43`
  - `soft_deleted_records` (`deleted_at IS NOT NULL`): `84`
- **Available Backups (`/root/careid_backups/`):**
  - `careid_db_pet_photo_20261219_103938.sql.gz` (`5.4M`)
  - `careid_db_soft_delete_20261219_101143.sql.gz` (`5.4M`)
  - `careid_backend_soft_delete_20261219_101143.tar.gz` (`74M`)
  - `careid_pet_photos_20261219_103938.tar.gz` (`88K`)

---

## 7. Deployment & Rollback Plan (Requires Explicit Approval)

### Deploy
1. Back up the current `/www/wwwroot/careid/backend/src/modules/ocr/infrastructure/database/ocr.repository.ts` to `/root/careid_backups/`.
2. Upload local `src/modules/ocr/infrastructure/database/ocr.repository.ts`.
3. Run `npm run build` in `/www/wwwroot/careid/backend`.
4. Run `pm2 restart careid-backend --update-env`.
5. Verify `pm2 status careid-backend` is `online` and `GET https://careapi.vnvision.in/api/v1/health` returns `HTTP 200`.

### Rollback
1. Restore the backed-up `ocr.repository.ts` from `/root/careid_backups/`.
2. Run `npm run build && pm2 restart careid-backend --update-env`.
3. Verify `GET https://careapi.vnvision.in/api/v1/health` returns `HTTP 200`.
