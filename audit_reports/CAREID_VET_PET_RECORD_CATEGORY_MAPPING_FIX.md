# CareID — Veterinary Pet Record Category Mapping Fix

**Date:** 2026-12-14  
**Scope:** Backend (`D:\careid\backend`) & Patient App (`D:\careid\CAREID_patient_app`)  
**Environment:** Local Docker integration stack (`careid-local-integration`) + Physical Android `0025565BN000479` (`adb reverse tcp:3001 tcp:3001`)

## 1. Root Cause Analysis

When uploading a Pet Record (e.g., **Medical Record**) in the Patient App, the user-selected category was dropped before persistence:

1. **`confirmed_ocr_notes.dart`** excluded `'category'` and never persisted `petCategory`, `recordCategory`, `documentCategory`, or `selectedSubCategory` inside `medical_records.clinical_notes` (`careid.ocr.v1`).
2. **`upload_medical_record_page.dart` → `captured_document_preview_page.dart` → `ocr_processing_report_page.dart` → `choose_record_category_page.dart`** did not propagate an explicit `petCategory` token (`CLINICAL_RECORD` | `MEDICAL_RECORD` | `VACCINATION`), and `_normalizePreservedCategory()` defaulted pet categories to `'GENERAL_MEDICAL'`.
3. **Backend `PetRepository.getPetDocuments()`** and **Patient App `pet_profile_page.dart`** mixed explicit category fields with OCR-extracted `documentType` and title text in one candidate list. For records without an explicit persisted category, Gemini OCR's `"documentType": "Clinical Consultation"` caused both of Luna's records to classify as `CLINICAL_RECORD` (`ALL = 2`, `CLINICAL_RECORD = 2`, `MEDICAL_RECORD = 0`, `VACCINATION = 0`).

## 2. Changes Applied

### Patient App (`D:\careid\CAREID_patient_app`)
- [confirmed_ocr_notes.dart](file:///D:/careid/CAREID_patient_app/lib/features/records/data/confirmed_ocr_notes.dart): Persist `petCategory`, `recordCategory`, `documentCategory`, and `selectedSubCategory` inside `careid.ocr.v1` JSON when non-empty.
- [upload_medical_record_page.dart](file:///D:/careid/CAREID_patient_app/lib/features/records/presentation/pages/upload_medical_record_page.dart): Added `_resolvePetCategoryToken()` (`Clinical Record` → `CLINICAL_RECORD`, `Medical Record` → `MEDICAL_RECORD`, `Vaccination` → `VACCINATION`) and forwarded `'petCategory'` to `capturedDocumentPreview` and `ocrProcessingReport`.
- [captured_document_preview_page.dart](file:///D:/careid/CAREID_patient_app/lib/features/records/presentation/pages/captured_document_preview_page.dart): Preserved and forwarded optional `'petCategory'` to `ocrProcessingReport`.
- [ocr_processing_report_page.dart](file:///D:/careid/CAREID_patient_app/lib/features/records/presentation/pages/ocr_processing_report_page.dart): Accepted `subCategory`/`petCategory` and preserved `'subCategory'`, `'petCategory'`, and `'recordCategory'` in `extractedData` forwarded to `reviewHealthRecord`.
- [choose_record_category_page.dart](file:///D:/careid/CAREID_patient_app/lib/features/records/presentation/pages/choose_record_category_page.dart):
  - Updated `_normalizePreservedCategory()` and `_categoryDisplayLabel()` for `VACCINATION`, `CLINICAL_RECORD`, and `MEDICAL_RECORD`.
  - Read `petCategory ?? recordCategory ?? category` on init so destination screen displays the selected pet category.
  - Explicitly wrote `petCategory`, `recordCategory`, and `documentCategory` before calling `confirmedOcrNotes(_data)` when `_selectedDestination == 'PET'`.
- [pet_profile_page.dart](file:///D:/careid/CAREID_patient_app/lib/features/pet/presentation/pages/pet_profile_page.dart): Updated `_classifyUploadedPetDoc()` to parse `clinicalNotes` JSON and honor explicit `petCategory`/`recordCategory`/`documentCategory`/`category` **first** before falling back to legacy `recordType`/`documentType`/`title`.

### Backend (`D:\careid\backend`)
- [pet.repository.ts](file:///D:/careid/backend/src/modules/pet/infrastructure/database/pet.repository.ts): Updated `classifyCategory()` inside `getPetDocuments()` to check explicit user-selected fields (`ocr?.petCategory`, `ocr?.recordCategory`, `ocr?.documentCategory`, `ocr?.category`) first via `matchExplicitCategory()`. OCR `documentType`, attachment categories, and `title` are used **only** as a fallback for legacy records with no explicit persisted category.
- [pet.repository.spec.ts](file:///D:/careid/backend/src/modules/pet/tests/pet.repository.spec.ts): Added unit test confirming explicit `petCategory: 'MEDICAL_RECORD'` is preserved even when OCR `documentType` is `'Clinical Consultation'`, and likewise for `CLINICAL_RECORD`, `VACCINATION`, and legacy fallback.

### Doctor App (`D:\careid\CAREID_doctor_app`)
- Inspected [pet_records_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/pet_records_screen.dart): `_vetCategories` (`All Records`, `Clinical Record`, `Medical Record`, `Vaccination`) and `normalizedDocCat` filtering already match the backend enum values directly. No Doctor App code edits or rebuild were needed.

## 3. Verification Evidence

| Check | Result |
| --- | --- |
| Backend `npm run build` | **PASS** (exit 0) |
| Backend `npx jest src/modules/pet/tests/pet.repository.spec.ts --runInBand` | **PASS** (11/11 tests) |
| Docker rebuild `docker compose -f D:\careid\docker-compose.integration.yml up -d --build backend` | **PASS** (container recreated & started) |
| `GET /api/v1/health` & `GET /api/v1/ready` | **PASS** (HTTP 200, `database: "connected"`) |
| Patient App `flutter analyze` (6 modified files) | **PASS** (0 errors; 18 pre-existing warnings/info) |
| Patient App `flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:3001/api/v1` | **PASS** (`app-debug.apk` built) |
| `adb -s 0025565BN000479 install -r app-debug.apk` | **PASS** (`Success`, data preserved) |
| Patient App launch on unlocked `0025565BN000479` | **PASS** (Home screen loaded `PhaseThreeA Synthetic54928981`) |
| Live API auth isolation (`GET /doctors/pets/04de6a65-.../documents`) | **PASS** (Authorized Vet `Dr. Biswann Prhan`: 200; Human Doctor `+16505550003`: 403; Unassigned Vet `+14155550199`: 403) |

## 4. Legacy Data Handling

Luna's two existing records in `careid_integration_db` (`medical_records`):
- `d7c56127-76a7-42ef-bbe8-bf7d641f6783` (`SUMMIT VETERINARY HOSPITAL & ANIMAL CLINIC`)
- `929608d7-e764-4e24-85dc-146061ec598d` (`Summit Veterinary Hospital & Animal Clinic Patient Record`)

Neither row contains an explicit persisted user-selected `petCategory`. Per data-safety rules, **neither row was deleted or blindly migrated**; both remain `CLINICAL_RECORD` via legacy fallback until a user explicitly uploads/reclassifies them. All **new** pet record uploads now persist the exact user-selected category end-to-end.
