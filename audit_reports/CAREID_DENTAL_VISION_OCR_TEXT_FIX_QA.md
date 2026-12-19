# CareID — Dental & Vision OCR Extracted Document Text Fix QA Report

**Date:** 2026-12-18  
**Project Root:** `D:\careid`  
**Patient App:** `D:\careid\CAREID_patient_app`  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Target Device:** `0025565BN000479` (`com.example.care_id_doctor_app`)  

---

## 1. Confirmed Root Cause

1. **Empty `OCRPage.rawText` for Dental & Vision OCR Jobs:**
   - In `backend/src/modules/ocr/infrastructure/clients/gemini-ocr.client.ts`, `extractDentalRecord` (lines `388–414`) and `extractVisionRecord` (lines `419–461`) extract structured fields + `summaryText`, without requesting `rawText`.
   - In `backend/src/modules/ocr/presentation/controllers/ocr.controller.ts` (`extractDentalRecord` lines `441–483`, `extractVisionRecord` lines `490–530`), `registerAiOcrJob` stores `extractedFields`, while `OCRPage.rawText` remains empty (`0` chars).
   - `MedicalRecordRepository.findOcrMetadataForAttachmentIds` (`backend/src/modules/medical-record/infrastructure/database/medical-record.repository.ts:911–941`) only reads `OCRPage.rawText`, so the backend returned `ocrText: undefined` (`null` in JSON) for Dental and Vision records.
2. **Patient App Did Not Read `careid.ocr.v1` Structured OCR Data:**
   - When the patient confirms OCR extraction (`confirmed_ocr_notes.dart`), the full OCR-extracted payload is persisted in `MedicalRecord.clinicalNotes` as `careid.ocr.v1` JSON (`"source": "PATIENT_OCR_CONFIRMED"`).
   - `RecordDetailData.fromBackendJson` (`record_detail_data.dart:555`) only read `json['ocrText']` through `sanitizeOcrDisplayText`, which also returned `null` for JSON objects.
   - `DentalRecordDetailPage` (which renders Medical, Dental, and Vision `RecordDetailData` via `app_routes.dart:236-247`) therefore received `ocrText == null` and displayed `"OCR text is not available for this document."`.

---

## 2. OCR Data Storage Location (Verified in Production PostgreSQL, Read-Only)

Inspection of the production database confirmed OCR data **already exists** for both target records in `MedicalRecord.clinicalNotes` (`careid.ocr.v1`, `source: "PATIENT_OCR_CONFIRMED"`) and `OCRJob.extractedFields`:

1. **Dental (`Clinical Dental Record`, `Alliance Dental Care`, Service Date `2026-12-17`):**
   - `MedicalRecord.id`: `dca22d7d-1516-4f8c-a783-bad71c38b4da`
   - `OCRJob.id`: `0141d33b-643b-438a-96cf-edbc397d7fa6` (`status: COMPLETED`, `pages[0].rawText.length = 0`)
   - `OCRJob.extractedFields`: `title`, `documentDate`, `clinicName`, `dentistName`, `procedureOrTooth` (`Tooth #3, Tooth #30`)
   - `MedicalRecord.clinicalNotes`: `careid.ocr.v1` JSON (`805` chars) containing `title`, `documentDate`, `attendingDoctor` (`Dr. Maya Lin, DDS`), `facilityName` (`Alliance Dental Care`), and `clinicalNotes` narrative.
2. **Vision (`Clinical Optometric Record`, `Alliance Eye & Vision Care`, Service Date `2026-12-18`):**
   - `MedicalRecord.id`: `c212e0c6-1ac8-4bf0-9d32-168f51214071`
   - `OCRJob.id`: `a300926d-d2e2-4afb-b53c-034951e5ecf6` (`status: COMPLETED`, `pages[0].rawText.length = 0`)
   - `OCRJob.extractedFields`: `title`, `clinicOrOptometrist`, `prescribingDoctor`, `rightEyeSphere` (`-1.25`), `leftEyeSphere` (`-1.50`), `pupillaryDistance` (`64 mm (Distance) / 61 mm (Near)`)
   - `MedicalRecord.clinicalNotes`: `careid.ocr.v1` JSON (`1,183` chars) containing `title`, `documentDate`, `attendingDoctor` (`Dr. Samantha Reed, OD`), `facilityName` (`Alliance Eye & Vision Care`), and `clinicalNotes` with `OD (Right Eye)`, `OS (Left Eye)`, `ADD`, `PD`, `PRISM`, and clinical summary.

---

## 3. Backend / API Mapping Findings

- Production backend was **not modified or deployed** (per strict requirement).
- The existing production API already returns `clinicalNotes` (`careid.ocr.v1` JSON), `ocrStatus`, `ocrJobId`, `encounters`, `recipientType`, and `familyMemberId` on `GET /records/dental`, `GET /records/vision`, and `GET /patients/:id/medical-records`.

---

## 4. Flutter Changes Implemented

1. **[ocr_document_formatter.dart](file:///D:/careid/CAREID_patient_app/lib/features/records/presentation/utils/ocr_document_formatter.dart) (New):**
   - Parses `rawOcrText` (verbatim transcript, legacy `Extracted Fields:` text, or structured JSON) and falls back to `rawClinicalNotes` **only** when `source == 'PATIENT_OCR_CONFIRMED'` / `schemaVersion` starts with `careid.ocr.` (or legacy OCR format) and `ocrStatus != 'FAILED'`.
   - Never displays manual vault notes (e.g., `"Uploaded securely via CareID Vault"`), malformed JSON, raw `{}`/`[]`, or technical keys (`schemaVersion`, `source`, `raw`, etc.).
   - Formats Dental and Vision records into clean human-readable sections (`Patient Information`, `Dental Examination`, `Right Eye (OD)`, `Left Eye (OS)`, `Optical Measurements`, `Clinical Findings`, `Diagnosis`, `Treatment / Recommendations`, `Additional Extracted Details`) while preserving all measurements, tooth numbers, dates, and clinical wording verbatim.
   - Marks structured-field output with `isStructuredFallback: true` (`"Extracted Document Information"`) rather than claiming a verbatim transcript.
2. **[record_detail_data.dart](file:///D:/careid/CAREID_patient_app/lib/features/records/presentation/models/record_detail_data.dart):**
   - Updated `RecordDetailData.fromBackendJson` to populate `ocrText` via `OcrDocumentFormatter.formatForDisplay(...)`.
3. **[dental_record_detail_page.dart](file:///D:/careid/CAREID_patient_app/lib/features/records/presentation/pages/dental_record_detail_page.dart):**
   - Updated `_buildExtractedOcrTextSection()` to render `FormattedOcrDocument` sections cleanly inside the existing `Extracted Document Text` card (`#F8F9FF` scrollable container with `SelectionArea`), preserving existing typography, spacing, colors, and empty state (`"OCR text is not available for this document."`).

---

## 5. Existing-Record Verification Results

- Verified against exact production payloads for:
  - `Clinical Dental Record` (`Alliance Dental Care`, `2026-12-17`) -> renders `Extracted Document Information`, `Patient Information`, `Dental Examination` (`Tooth Numbers / Procedure: Tooth #3, Tooth #30` + clinical findings).
  - `Clinical Optometric Record` (`Alliance Eye & Vision Care`, `2026-12-18`) -> renders `Extracted Document Information`, `Patient Information`, and `Clinical Findings` with exact `OD`/`OS`/`ADD`/`PD`/`PRISM` values.

---

## 6. Test & Analysis Results

- **Static Analysis:**
  - `flutter analyze lib/features/records/presentation/utils/ocr_document_formatter.dart lib/features/records/presentation/models/record_detail_data.dart lib/features/records/presentation/pages/dental_record_detail_page.dart`: `0` errors (`0` issues in `ocr_document_formatter.dart`; `9` pre-existing warnings/infos in `record_detail_data.dart` and `dental_record_detail_page.dart`).
- **Automated Widget & Unit Tests (`flutter test test/dental_vision_ocr_text_test.dart test/record_duplicate_preview_ocr_test.dart`):**
  - **10/10 passed:**
    - Dental OCR confirmed payload rendering without raw JSON.
    - Vision OCR confirmed payload rendering with exact optical measurements and family-member ownership preserved.
    - Structured JSON conversion (`rightEyeSphere`, etc.) into readable `Right Eye (OD)` / `Left Eye (OS)` sections.
    - Empty state for manual vault notes, null, malformed JSON, and `ocrStatus: "FAILED"`.
    - Long document scrolling without overflow at `360dp`, `393dp`, and `412dp`.
    - Existing `record_duplicate_preview_ocr_test.dart` regression suite.

---

## 7. APK Build & Installation Status

- **Build Command:** `flutter build apk --release --target-platform android-arm64 --dart-define=USE_LOCAL_BACKEND=false`
  - Result: **Succeeded** (`build\app\outputs\flutter-apk\app-release.apk`, `54,152,157` bytes / `51.6 MB`).
  - API Configuration: `USE_LOCAL_BACKEND=false` -> `https://careapi.vnvision.in/api/v1` (`lib/core/network/api_constants.dart`).
- **Device Installation:** `adb -s 0025565BN000479 install -r build\app\outputs\flutter-apk\app-release.apk`
  - Result: **Success** (`Performing Streamed Install`), app data preserved, app launched on device.

---

## 8. Remaining Limitations

- Because production backend changes were out of scope without separate approval, newly uploaded Dental/Vision OCR jobs still store `OCRPage.rawText` as empty on the server, while the Patient App formats `careid.ocr.v1` structured OCR data cleanly on the client.
- Older legacy records uploaded before OCR confirmation (e.g., `df4d8702...` and `737aba22...` with `"Uploaded securely via CareID Vault"` and no OCR job) genuinely have no OCR data and intentionally display `"OCR text is not available for this document."`.
