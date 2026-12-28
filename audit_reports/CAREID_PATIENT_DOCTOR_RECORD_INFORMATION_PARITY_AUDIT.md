# CareID — Patient App vs Doctor App Record Information Parity Audit (Read-Only)

**Date:** 2026-12-26  
**Scope:** Read-only audit across Backend (`D:\careid\backend`), Patient App (`D:\careid\CAREID_patient_app`), and Doctor App (`D:\careid\CAREID_doctor_app`).  
**Status:** No source files, APIs, database records, migrations, deployments, or APKs were modified.

---

## 1. Executive Summary

After the Doctor App `1.0.25`/`1.0.26` OCR updates, **the backend now returns the same core OCR data to authorized doctors** (`ocrJobId`, `ocrStatus`, `ocrText`, `ocrConfidence`, `ocrDocumentType`, `ocrExtractedFields`, plus per-attachment OCR metadata). However, **Doctor App still displays less structured medical, vision, and dental information than Patient App** due to **five specific frontend parsing & routing gaps**:

1. **Doctor App only runs `OcrContentFormatter.parseFields(...)` on `ocrExtractedFields[]`**, whereas Patient App's `OcrDocumentFormatter.parse(...)` extracts structured sections from **both `ocrText` JSON/legacy text AND `clinicalNotes` confirmed OCR JSON (`careid.ocr.*` / `PATIENT_OCR_CONFIRMED`)**.
2. **Exact key-set mismatches** cause valid fields (such as `laboratoryInvestigations`, `documentedDiagnosis`, `advisedInvestigations`, `rightEyeSphere`/`leftEyeSphere`/`rightEyeCylinder`/`leftEyeCylinder`/`rightEyeAxis`/`leftEyeAxis`, `clinicOrOptometrist`, `procedureOrTooth`, `toothNumbers`, `dentistName`, `attendingDoctor`, `clinicName`, `summaryText`, `personalNotes`, `drugName`, and `additionalFields[]`) to either be **ignored by `ClinicalNotesParser`** or **dumped into `Additional Extracted Details`** in Doctor App.
3. **Doctor App `OcrContentFormatter` does not filter internal technical keys** (`schemaVersion`, `source`, `verifiedByClinician`, `ocrJobId`, `verificationStatus`, `confidence`, `engine`, `isSimulated`, `isIdentityMismatch`, `recipientType`, `familyMemberId`, etc.), which clutter `Additional Extracted Details`.
4. **Doctor App splits rendering across two disconnected parsers**: `ClinicalNotesParser` (ignores Vision/Dental/Lab keys & strips `rawText`) and `OcrContentFormatter` (ignores `ocrText` JSON when `ocrExtractedFields` is empty).
5. **Doctor App `vision_records_screen.dart` and `dental_records_screen.dart` return hardcoded empty lists (`defaultItems = []`)**, so Vision/Dental records opened from `MedicalRecordsTimelineScreen` never reach `MedicalRecordDetailsScreen` (only records opened from `PatientProfileScreen` do).

---

## 2. Root Cause Summary

| Layer | Patient App | Doctor App | Parity Gap |
|---|---|---|---|
| **Backend DB** | `MedicalRecord` + `OCRJob` + `OCRPage.rawText` + `ExtractedField[]` | Same tables | None — identical source data |
| **Backend API** | `GET /medical-records`, `GET /medical-records/:id` return `ocrJobId`, `ocrStatus`, `ocrText`, `ocrConfidence`, `ocrDocumentType`, `ocrExtractedFields` (per-record + per-attachment) | `GET /doctors/patients/:id/medical-records`, `GET /doctors/clinical-subjects/family/:id/medical-records`, `GET /medical-records/:id` return the same fields after authorization checks | **Parity achieved** (note: `GET /doctors/clinical-subjects/family/:id/profile` still omits OCR, `vitalSigns`, `procedures`, `addenda`) |
| **App Data Model** | `RecordDetailData.fromBackendJson` passes **both** `ocrText` and `clinicalNotes` into `OcrDocumentFormatter.formatForDisplay(...)` | `MedicalRecordItem.fromApiJson` maps `ocrText`, `ocrExtractedFields`, `clinicalNotes`, `chiefComplaint`, `treatmentPlan`, `followUpInstructions`, `diagnoses`, `attachments` | Minor: `ocrText` JSON is **not** parsed into `StructuredOcrContentView` when `ocrExtractedFields` is empty |
| **OCR Formatter** | `OcrDocumentFormatter` parses JSON inside `ocrText` & `clinicalNotes`, unpacks `additionalFields[]`, handles Vision/Dental/Medical aliases, filters 25 `_technicalKeys` | `OcrContentFormatter` parses only `ocrExtractedFields[]`, misses 16+ Patient App aliases, does not unpack `additionalFields[]`, does not filter `_technicalKeys` | **Primary root cause of missing / misplaced sections** |
| **Record Details UI** | Unified `DentalRecordDetailPage` renders structured `OcrDocumentFormatter` output | `MedicalRecordDetailsScreen` runs `ClinicalNotesParser` (limited keys) + `StructuredOcrContentView` (only for `ocrExtractedFields`) | **Dual-parser split loses structured content** |
| **Vision/Dental List Routing** | Routes directly to unified `DentalRecordDetailPage` | `VisionRecordsScreen` & `DentalRecordsScreen` have `defaultItems = []` | Timeline taps on Vision/Dental show empty screens |

---

## 3. Medical Records — Field-by-Field Comparison

| Field | Database | Backend API (Doctor) | Patient App (`ocr_document_formatter.dart`) | Doctor App (`ocr_content_formatter.dart`) | Finding |
|---|---|---|---|---|---|
| Document Title / Type / Date | `MedicalRecord` / `ExtractedField` | Available | Displayed (`Patient Information`) | Displayed (`Document Information`) | Available and displayed |
| `clinicName`, `attendingDoctor` | `ExtractedField` / OCR JSON | Available | Displayed (`:249–256`) | **Missing from `_documentKeys`** | Hidden in Additional Extracted Details |
| `documentedDiagnosis` | `ExtractedField` / OCR JSON | Available | Displayed (`Diagnosis`, `:383`) | **Missing from `_diagnosisKeys`** | Hidden in Additional Extracted Details |
| `medications[]` (`name`, `strength`, `dose`, `route`, `frequency`, `instructions`) | `ExtractedField` / OCR JSON | Available | Displayed (`:393, 560–578`) | Displayed as cards | Available and displayed (`drugName` alias missing in Doctor App) |
| `laboratoryInvestigations` | `ExtractedField` / OCR JSON | Available | Displayed (`Investigations / Measurements`, `:403`) | **Missing from `_labKeys`** | Hidden in Additional Extracted Details |
| `referenceRange` (on lab items) | `ExtractedField` / OCR JSON | Available | Displayed inline `(Ref: ...)` (`:588–592`) | Shown in `extra` line | Available and displayed (formatting difference) |
| Vital Signs | `VitalSigns[]` / `ExtractedField` | Available | Displayed if in OCR JSON | Displayed if in `ocrExtractedFields` | **DB `vitalSigns[]` relation not rendered in Doctor App `MedicalRecordDetailsScreen`** |
| `summaryText`, `personalNotes` | `ExtractedField` / OCR JSON | Available | Displayed (`Clinical Findings`, `:298, 371`) | **Missing from `_clinicalNotesKeys`** | Hidden in Additional Extracted Details |
| `advisedInvestigations` | `ExtractedField` / OCR JSON | Available | Displayed (`Treatment / Recommendations`, `:414`) | **Missing from `_treatmentKeys`** | Hidden in Additional Extracted Details |
| `additionalFields` (`[{label, value}]`) | `ExtractedField` / OCR JSON | Available | Unpacked cleanly (`:282, 529–543`) | **Not unpacked** | Hidden / poorly formatted in Additional Extracted Details |
| Technical keys (`schemaVersion`, `source`, `verifiedByClinician`, etc.) | OCR JSON | Available | Filtered (`:48–73`) | **Not filtered** | Clutters Additional Extracted Details |
| Structured JSON in `ocrText` / `clinicalNotes` (when `ocrExtractedFields` is empty) | `OCRPage.rawText` / `MedicalRecord.clinicalNotes` | Available | Parsed & displayed (`:118–170`) | **Ignored by `OcrContentFormatter`** | Lost / shown only as raw text blob |

---

## 4. Vision Records — Field-by-Field Comparison

| Field | Database | Backend API (Doctor) | Patient App (`ocr_document_formatter.dart`) | Doctor App (`ocr_content_formatter.dart`) | Finding |
|---|---|---|---|---|---|
| `clinicOrOptometrist` | OCR JSON / `ExtractedField` | Available | Displayed (`Clinic / Optometrist`, `:251, 265`) | **Missing from `_documentKeys`** | Hidden in Additional Extracted Details |
| `rightEyeSphere`, `rightEyeCylinder`, `rightEyeAxis` | OCR JSON / `ExtractedField` | Available | Displayed (`Right Eye (OD)`, `:312–324`) | **Missing from `_rightEyeKeys`** (only `sphereod`, `cylinderod`, `axisod` exist) | Hidden in Additional Extracted Details |
| `leftEyeSphere`, `leftEyeCylinder`, `leftEyeAxis` | OCR JSON / `ExtractedField` | Available | Displayed (`Left Eye (OS)`, `:326–338`) | **Missing from `_leftEyeKeys`** (only `sphereos`, `cylinderos`, `axisos` exist) | Hidden in Additional Extracted Details |
| `rightEye` / `leftEye` nested objects | OCR JSON / `ExtractedField` | Available | Not handled as nested objects | **Parsed & displayed** | Doctor App advantage |
| `addPower`, `pupillaryDistance`, `prism` | OCR JSON / `ExtractedField` | Available | Displayed (`Optical Measurements`, `:340–354`) | Displayed (`Refraction Details`) | Available and displayed |
| `visualAcuity` / `{"test":"Visual Acuity","value":"20/20"}` | OCR JSON / `ExtractedField` | Available | In `laboratoryInvestigations` or findings | Displayed (`Visual Acuity`) | Available and displayed |
| `eyePressure` / `iop` | OCR JSON / `ExtractedField` | Available | In `laboratoryInvestigations` or extra | Displayed (`Eye Pressure (IOP)`) | Available and displayed |
| Vision list screen navigation | N/A | Available | Routes to `DentalRecordDetailPage` | `VisionRecordsScreen` returns `defaultItems = []` (`:89–90`) | **Available in API, not reachable from Timeline** |

---

## 5. Dental Records — Field-by-Field Comparison

| Field | Database | Backend API (Doctor) | Patient App (`ocr_document_formatter.dart`) | Doctor App (`ocr_content_formatter.dart`) | Finding |
|---|---|---|---|---|---|
| `dentistName` | OCR JSON / `ExtractedField` | Available | Displayed (`Attending Dentist`, `:255, 270`) | **Missing from `_documentKeys`** | Hidden in Additional Extracted Details |
| `procedureOrTooth` | OCR JSON / `ExtractedField` | Available | Displayed (`Dental Examination`, `:287–295`) | **Missing from `_toothKeys`** | Hidden in Additional Extracted Details |
| `toothNumbers` (plural) | OCR JSON / `ExtractedField` | Available | Displayed (`Dental Examination`, `:287`) | **Missing from `_toothKeys`** (only singular `toothnumber` exists) | Hidden in Additional Extracted Details |
| `dentalChart` / `teeth[]` (tooth-wise JSON) | OCR JSON / `ExtractedField` | Available | Flattened string only | **Separate card per tooth** | Doctor App advantage |
| `dentalExamination`, `procedures` | OCR JSON / `ExtractedField` | Available | Displayed (`Dental Examination`) | Displayed | Available and displayed |
| Dental list screen navigation | N/A | Available | Routes to `DentalRecordDetailPage` | `DentalRecordsScreen` returns `defaultItems = []` (`:78–79`) | **Available in API, not reachable from Timeline** |

---

## 6. Exact Affected File Paths & Line References

1. **Doctor App OCR Formatter (primary fix):** [ocr_content_formatter.dart](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/ocr_content_formatter.dart)
   - `_documentKeys` (`:98–126`): add `clinicname`, `clinicoroptometrist`, `attendingdoctor`, `dentistname`.
   - `_rightEyeKeys` (`:145–158`): add `righteyesphere`, `righteyecylinder`, `righteyeaxis`, `righteyeadd`.
   - `_leftEyeKeys` (`:160–173`): add `lefteyesphere`, `lefteyecylinder`, `lefteyeaxis`, `lefteyeadd`.
   - `_toothKeys` (`:207–222`): add `procedureortooth`, `toothnumbers`.
   - `_diagnosisKeys` (`:247–260`): add `documenteddiagnosis`.
   - `_labKeys` (`:294–304`): add `laboratoryinvestigations`.
   - `_clinicalNotesKeys` (`:306–316`): add `summarytext`, `personalnotes`.
   - `_treatmentKeys` (`:318–331`): add `advisedinvestigations`.
   - `_parseMedication` (`:419–421`): add `drugname` alias.
   - Add `_technicalKeys` set mirroring Patient App (`ocr_document_formatter.dart:48–73`) so internal metadata does not clutter **Additional Extracted Details**.
   - Add `parseJsonPayload(Map<String, dynamic> map)` & `additionalFields` (`[{label, value}]`) unpacking so `ocrText` JSON and confirmed `clinicalNotes` JSON parse into the exact same `ParsedOcrContent` sections even when `ocrExtractedFields` is empty.
2. **Doctor App Record Details:** [medical_record_details_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/medical_record_details_screen.dart)
   - Pass `ocrText` (when JSON/legacy structured) as a fallback source to `OcrContentFormatter` when `extractedFields` is empty — keeping **View Raw OCR Text** strictly separate.
   - Optionally display DB-level `vitalSigns[]`, `procedures[]`, `treatmentPlan`, and `followUpInstructions` directly from `MedicalRecordItem` so they are never hidden when absent from OCR fields.
3. **Doctor App Vision & Dental Timeline Routing:**
   - [medical_records_timeline_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/medical_records_timeline_screen.dart#L960-L978) currently pushes Vision/Dental records to `AppRoutes.visionRecords` / `AppRoutes.dentalRecords`, which return `defaultItems = []` ([vision_records_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/vision_records_screen.dart#L89-L90), [dental_records_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/dental_records_screen.dart#L78-L79)).
   - Either route record-tap directly to `AppRoutes.medicalRecordDetails` (matching `PatientProfileScreen` and Patient App's unified `DentalRecordDetailPage`) or wire live API loading into those two screens.
4. **Patient App Reference Formatter:** [ocr_document_formatter.dart](file:///D:/careid/CAREID_patient_app/lib/features/records/presentation/utils/ocr_document_formatter.dart#L48-L655).
5. **Doctor App Legacy Parser:** [clinical_notes_parser.dart](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/clinical_notes_parser.dart#L101-L133).
6. **Backend (read-only note):** `DoctorService.getFamilyMemberClinicalProfile` ([doctor.service.ts](file:///D:/careid/backend/src/modules/doctor/application/use-cases/doctor.service.ts#L2318-L2325)) still omits `vitalSigns`, `procedures`, `addenda`, and OCR metadata (though `getFamilyMemberMedicalRecords` and `getRecordById` already return them).

---

## 7. Record Identity, Attachment Isolation & Security Verification

- **Verified:** Each attachment keeps its own `ocrJobId`, `ocrStatus`, `ocrText`, `ocrConfidence`, `ocrDocumentType`, and `ocrExtractedFields` independently in both `MedicalRecordService.attachOcrMetadata` and `DoctorService.attachOcrMetadataToRecords`.
- **Verified:** Authorization gates (`DoctorPatientAccessService.verifyAccess`, `verifySubjectConsentForClinician`, `verifyFamilyMemberCategoryAccess`, and `isVeterinaryClinicalRecord`) execute **before** any OCR query runs.
- **No authorization change is needed** to achieve full information parity.

---

## 8. Recommended Minimal Implementation Plan

1. **Extend `OcrContentFormatter`** in `CAREID_doctor_app` with:
   - All missing Patient App key aliases (`rightEyeSphere`, `leftEyeSphere`, `clinicOrOptometrist`, `dentistName`, `procedureOrTooth`, `toothNumbers`, `laboratoryInvestigations`, `documentedDiagnosis`, `advisedInvestigations`, `summaryText`, `personalNotes`, `attendingDoctor`, `clinicName`, `drugName`).
   - `additionalFields[]` (`[{label, value}]`) unpacking.
   - `_technicalKeys` filtering so metadata never clutters `Additional Extracted Details`.
   - `parseFromSources(extractedFields: ..., rawOcrText: ..., rawClinicalNotes: ...)` so JSON in `ocrText` or confirmed `clinicalNotes` renders identically to `ocrExtractedFields` without duplicating items.
2. **Wire `parseFromSources` in `MedicalRecordDetailsScreen`** (still preserving the separate **View Raw OCR Text** expander and existing CareID UI tokens).
3. **Route Vision & Dental record taps in `MedicalRecordsTimelineScreen` directly to `AppRoutes.medicalRecordDetails`** (same pattern as `PatientProfileScreen` and Patient App), eliminating the empty `defaultItems = []` dead end.
4. **No backend changes required** for parity on `MedicalRecordDetailsScreen` (all required fields are already returned to authorized doctors).

---

## 9. Regression & Security Test Requirements

- **Unit tests:** Every Patient App alias (`rightEyeSphere`, `leftEyeSphere`, `procedureOrTooth`, `toothNumbers`, `laboratoryInvestigations`, `documentedDiagnosis`, `advisedInvestigations`, `summaryText`, `personalNotes`, `clinicOrOptometrist`, `dentistName`, `drugName`), `additionalFields[]` unpacking, `_technicalKeys` suppression, `ocrText` JSON fallback when `ocrExtractedFields` is empty, deduplication when both exist, and malformed JSON preservation.
- **Widget tests:** Verify zero raw JSON in normal UI, no overflow at `360dp`, `393dp`, and `412dp`, and independent rendering for multi-attachment records.
- **Security checks:** Re-confirm no changes to backend auth, consent, or family-member isolation; verify `MedicalRecordDetailsScreen` never displays data from another record/patient or mixes AI insights with OCR text.

---

**Audit complete — waiting for your explicit approval before implementing any changes.**
