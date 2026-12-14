# CareID — Pet Uploaded Document Viewer & Category Synchronization E2E Report

**Date:** 2026-12-14  
**Environment:** Local Docker Integration (`careid-local-integration`, `http://127.0.0.1:3001/api/v1`, PostgreSQL `careid_integration_db`)  
**Physical Android Device:** `0025565BN000479` (`adb reverse tcp:3001 tcp:3001`)

---

## 1. Root Cause
1. **Patient App:** `_buildUploadedRecordCard()` in `pet_profile_page.dart` rendered uploaded pet documents as non-interactive containers with no navigation to a document viewer.
2. **Backend:** `PetRepository.getPetDocuments()` initially queried non-existent columns (`recordType`, `category`, `description`, `notes`, `recordDate`, `facilityName`, `doctorName`) on `MedicalRecord` instead of parsing `careid.ocr.v1` JSON stored in `medical_records.clinical_notes`. Additionally, `serveAttachmentFile` (`GET /attachments/file/:filename`) explicitly blocks veterinarians, leaving no authorized way for veterinary doctors to view uploaded pet attachment images/PDFs.
3. **Doctor App:** `PetRecordsScreen` included a standalone `Pets` filter chip (plus `Clinical Notes` and `Lab Reports`) and had no tap-to-view document detail screen for uploaded pet documents.

## 2. Modified Files

### Backend (`D:\careid\backend`)
- [`pet.repository.interface.ts`](file:///D:/careid/backend/src/modules/pet/domain/repositories/pet.repository.interface.ts): Extended `PetDocumentRecord` / `PetDocumentAttachmentRecord` with `originalName`, `virusScanStatus`, `documentType`, `documentDate`, `sourceType`, `status`, `isVerified`, `clinicalNotes`, `extractedData`, and added `PetDocumentAttachmentFileRecord` + `findPetDocumentAttachment()`.
- [`pet.repository.ts`](file:///D:/careid/backend/src/modules/pet/infrastructure/database/pet.repository.ts):
  - Parses `careid.ocr.v1` JSON from `medical_records.clinical_notes` into `extractedData` and clean metadata fields (`documentType`, `documentDate`, `doctorName`, `facilityName`, `description`).
  - Classifies strictly into `MEDICAL`, `DENTAL`, or `VISION` using explicit `category` / `documentCategory` / `recordCategory` / `specialty` / `documentType` / attachment `category` / `title` — **never** scanning free-text `clinicalNotes` (so a wellness exam mentioning a future dental cleaning remains in `MEDICAL`).
  - Removes `storageUrl` / `storageKey` from API responses.
  - Added `findPetDocumentAttachment(petId, documentId, attachmentId)` enforcing exact `petId` + `documentId` + `attachmentId` ownership.
- [`pet.service.ts`](file:///D:/careid/backend/src/modules/pet/application/use-cases/pet.service.ts): Added `servePetDocumentAttachment()` with `verifyPetAccess()`, path-traversal guard, `X-Content-Type-Options: nosniff`, and `Cache-Control: private, no-store`.
- [`doctor-pet.controller.ts`](file:///D:/careid/backend/src/modules/pet/presentation/controllers/doctor-pet.controller.ts): Added `GET /api/v1/doctors/pets/:petId/documents/:documentId/attachments/:attachmentId/content`.
- Rebuilt and restarted `careid-integration-backend`.

### Patient App (`D:\careid\CAREID_patient_app`)
- [`pet_document_detail_page.dart`](file:///D:/careid/CAREID_patient_app/lib/features/pet/presentation/pages/pet_document_detail_page.dart): Dedicated CareID document viewer showing header metadata (title, pet name, category, document type, document date, upload date, scan/verification status), original uploaded image (`InteractiveViewer` zoom) or PDF (`PdfPreview`), and structured extracted OCR sections (Clinical Notes, Vitals, Symptoms, Medications, Laboratory Investigations, Recommendations, Additional Details — never raw JSON).
- [`pet_profile_page.dart`](file:///D:/careid/CAREID_patient_app/lib/features/pet/presentation/pages/pet_profile_page.dart): Made `_buildUploadedRecordCard()` tappable (`InkWell` + chevron) opening `PetDocumentDetailPage`.
- [`pet_document_detail_test.dart`](file:///D:/careid/CAREID_patient_app/test/pet_document_detail_test.dart): Widget test verifying structured OCR rendering without raw JSON.

### Doctor App (`D:\careid\CAREID_doctor_app`)
- [`pet_document_detail_screen.dart`](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/pet_document_detail_screen.dart): Matching CareID document viewer streaming attachment bytes strictly via `/doctors/pets/:petId/documents/:documentId/attachments/:attachmentId/content` with the doctor's JWT.
- [`pet_records_screen.dart`](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/pet_records_screen.dart):
  - Updated veterinary pet record filter bar to **exactly four categories in order**: **`All Records` | `Medical` | `Dental` | `Vision`** (removed standalone `Pets`, `Clinical Notes`, and `Lab Reports` from veterinary pet records; human doctor records and routes remain untouched).
  - Wired uploaded document cards to open `PetDocumentDetailScreen(petId, petName, document)`.
- [`pet_document_detail_test.dart`](file:///D:/careid/CAREID_doctor_app/test/pet_document_detail_test.dart): Widget test verifying structured OCR rendering without raw JSON.

---

## 3. Verification Results

| Check | Status | Details |
|---|---|---|
| Backend `npm run build` | PASS | Exited with code `0` |
| Backend Docker Rebuild (`careid-integration-backend`) | PASS | Rebuilt and started healthy (`http://127.0.0.1:3001/api/v1`) |
| Live API: `GET /doctors/pets/:lunaId/documents?category=ALL` | PASS | `200`, `count=1` (`929608d7-e764-4e24-85dc-146061ec598d`) |
| Live API: `GET /doctors/pets/:lunaId/documents?category=MEDICAL` | PASS | `200`, `count=1`, `category: MEDICAL`, `hasExtractedData: true`, `medsCount: 2`, `hasStorageUrlLeak: false` |
| Live API: `GET /doctors/pets/:lunaId/documents?category=DENTAL/VISION` | PASS | `200`, `count=0` (Luna's wellness exam mentioning future dental cleaning is NOT misclassified) |
| Live API: Authorized Vet Attachment Streaming | PASS | `200`, `Content-Type: image/jpeg`, `690162` bytes, `X-Content-Type-Options: nosniff` |
| Live API: Cross-Pet / Human Doctor / Unassigned Vet Stream | PASS | `403` for Barnaby's `petId`, `403` for human doctor (`+16505550003`), `403` for unassigned vet (`+14155550199`) |
| Patient App `flutter analyze` (modified/new files) | PASS (0 errors/warnings) | 1 info (`depend_on_referenced_packages` for `http`) |
| Patient App Widget Test (`pet_document_detail_test.dart`) | PASS | `1/1` passed |
| Doctor App `flutter analyze` (modified/new files) | PASS | `No issues found!` |
| Doctor App Widget Test (`pet_document_detail_test.dart`) | PASS | `1/1` passed |
| Patient App Debug APK Build & Install (`0025565BN000479`) | PASS | Built & installed via `adb install -r` |
| Doctor App Release APK Build & Install (`0025565BN000479`) | PASS | Built (`101.4MB`) & installed via `adb install -r` |
| Physical Android Interactive Tap/Image-Zoom Walkthrough | NOT TESTED | Both APKs are installed with `adb reverse tcp:3001 tcp:3001` active; live manual tap on Luna's document card in both apps ready for final visual check |
| New Dental/Vision Fictional Uploads | NOT TESTED | Existing PostgreSQL records preserved unmodified; only Luna's existing uploaded `MEDICAL` document (`929608d7-e764-4e24-85dc-146061ec598d`) was verified live |
