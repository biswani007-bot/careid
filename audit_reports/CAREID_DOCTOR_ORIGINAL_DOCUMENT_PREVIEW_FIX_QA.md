# CareID Doctor App — Original Patient Document Preview Fix QA Report

**Date:** 2026-12-18  
**Project Root:** `D:\careid`  
**Doctor App:** `D:\careid\CAREID_doctor_app`  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Device Verified:** `0025565BN000479` (`com.careid.doctor`)  

---

## 1. Exact Root Cause

1. **Primary Root Cause — `/attachments/:id/download-url` Returned 404 B2 Presigned URLs for Local-Disk Attachments:**
   - Production `B2StorageService.isConfigured()` is enabled (`careid-private-dev`), so `GET /api/v1/attachments/:id/download-url` returned a Backblaze B2 presigned URL (`914` bytes JSON).
   - However, the patient-uploaded medical, dental, and optometric attachments (`b36f0248...`, `95a187df...`, `be3d9c0e...`) are stored on the backend server's local disk (`/www/wwwroot/careid/backend/data/uploads/attachments/`, `existsOnDisk: true`) and had not been uploaded to B2, so fetching the B2 presigned URL returned **HTTP 404** (`"Original document is unavailable."`).
   - By contrast, the Patient App (`HealthRecordsService.downloadAttachmentBytes`) tries the authenticated direct stream endpoint `/api/v1/attachments/file/:filename` first and falls back to `/attachments/:id/download-url`.
2. **Secondary Root Cause — Unauthenticated Frame-1 `Image.network` Request (`HTTP 401`):**
   - `MedicalDocumentViewerScreen` previously rendered `Image.network(docUrl, headers: _authHeadersForUrl(docUrl))` on the first frame before `await SessionService().getAccessToken()` completed in `_initDocument()`, causing an unauthenticated `GET /api/v1/attachments/file/...` (`HTTP 401 Unauthorized` observed in production logs).

---

## 2. Files Modified

1. **[clinical_models.dart](file:///D:/careid/CAREID_doctor_app/lib/data/models/clinical_models.dart):**
   - Added optional `final String? attachmentId;` to `MedicalRecordItem`.
2. **[appointment_details_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/appointments/appointment_details_screen.dart):**
   - Updated `_previewVaultRecord(...)` to prefer the authenticated direct attachment endpoint `/api/v1/attachments/file/<fileName>` (matching Patient App) and pass `attachmentId: selected.id` for fallback.
3. **[medical_document_viewer_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/medical_document_viewer_screen.dart):**
   - Replaced frame-1 `Image.network` with `_loadDocumentBytes(record, docUrl)` which waits for `_authToken`, sends `Authorization: Bearer` only to CareID API hosts, falls back to `AttachmentService().getDownloadUrlStrict(record.attachmentId!)` **only** when `/attachments/file/...` returns `404` (never on `401`/`403`), validates JPEG/PNG/WEBP/PDF magic bytes, and renders via `Image.memory` / `PdfPreview`.
4. **[original_document_preview_regression_test.dart](file:///D:/careid/CAREID_doctor_app/test/original_document_preview_regression_test.dart) (New):**
   - Added regression tests for JPEG, PNG (presigned external URL without token leak), PDF (`PdfPreview`), `401`/`403` rejection, invalid/corrupt bytes rejection, multiple attachments picker, missing attachment state, back navigation, and `360dp`/`393dp`/`412dp` layouts.

---

## 3. API Responses & File Content Types (Verified)

- `GET /api/v1/medical-records/:id/attachments` -> `200 OK` (returns `fileName`, `originalName`, `mimeType: image/jpeg`, `storageUrl: /api/v1/attachments/file/...`).
- `GET /api/v1/attachments/file/:filename` (with `Authorization: Bearer`) -> `200 OK` streaming original `image/jpeg` bytes (`451,570`–`812,829` bytes; `virusScanStatus: CLEAN`, `checksum` verified).
- Backend authorization (`DoctorPatientAccessService.verifyAccess`, vet/pet boundaries, clinical subject isolation) remained untouched and enforced.

---

## 4. Test & Analysis Results

- **Static Analysis (`flutter analyze lib/`):** `0` compile errors (`35` pre-existing warnings/infos only).
- **Regression Tests (`flutter test test/original_document_preview_regression_test.dart test/insurance_badge_and_vault_preview_test.dart test/medical_document_viewer_test.dart test/appointment_details_test.dart`):**
  - **19/19 passed** across all 4 suites.

---

## 5. APK Build & Device Installation

- **Build Command:** `flutter build apk --release --target-platform android-arm64 --build-number=2004 --dart-define=USE_LOCAL_BACKEND=false`
  - **Result:** `√ Built build\app\outputs\flutter-apk\app-release.apk (41.5MB)` targeting `https://careapi.vnvision.in/api/v1`.
- **Install Command:** `adb -s 0025565BN000479 install -r build\app\outputs\flutter-apk\app-release.apk`
  - **Result:** `Performing Streamed Install: Success` (app data preserved).

---

## 6. Live Device Verification — All 4 Vault Records (`0025565BN000479`)

Verified under **Schedule → Appointment Details → Pre-authorized Vault Records**:

1. **Clinical Optometric Record (`LAB_REPORT`):** **PASS** — Original patient-uploaded optometric document rendered visibly in `MedicalDocumentViewerScreen` (`fixed_optometric_done.png`).
2. **Clinical Dental Record (`LAB_REPORT`):** **PASS** — Original patient-uploaded dental document rendered visibly in `MedicalDocumentViewerScreen` (`fixed_dental_verified.png`).
3. **Patient Medical Record (`GENERAL_MEDICAL`):** **PASS** — Original patient-uploaded medical document rendered visibly in `MedicalDocumentViewerScreen` (`fixed_medical.png`).
4. **Clinical Visit Record (`CONSULTATION`, 0 attachments):** **PASS** — Cleanly displayed `"No original document attachment is available for this record."` (`fixed_visit.png`) without fabricating a document.

---

## 7. Remaining Blockers

- None for Doctor App original document preview. (No backend changes were made or deployed.)
