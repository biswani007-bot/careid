# CareID — DoctorService Build Recovery & Production APK QA Report

**Date:** 2026-12-18  
**Project Root:** `D:\careid`  
**Doctor App:** `D:\careid\CAREID_doctor_app`  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Connected Device:** `0025565BN000479` (`com.careid.doctor`)  

---

## 1. Root Cause of Missing Methods

- Uncommitted changes from an earlier Doctor Profile & Credentials task (`doctor_registration_screen.dart`, `edit_doctor_profile_screen.dart`, `professional_credentials_screen.dart`, and `test/doctor_profile_credentials_sync_test.dart`) called five methods on `DoctorService` (`CAREID_doctor_app/lib/data/services/careid_api_services.dart`) that were not present in `careid_api_services.dart`:
  1. `DoctorService.detectAllowedImageFormat`
  2. `DoctorService.uploadRegistrationDocument`
  3. `DoctorService.uploadRegistrationPhoto`
  4. `DoctorService.uploadDoctorPhoto`
  5. `DoctorService.fetchDocumentFileBytes`
- This caused 6 `undefined_method` compile errors in `flutter analyze lib/` and blocked `flutter build apk --release`.

---

## 2. Files Modified & Methods Restored

- **[careid_api_services.dart](file:///D:/careid/CAREID_doctor_app/lib/data/services/careid_api_services.dart):**
  - `detectAllowedImageFormat(Uint8List bytes, String fileName)`: Validates JPEG (`0xFF 0xD8 0xFF`) and PNG (`0x89 0x50 0x4E 0x47 0x0D 0x0A 0x1A 0x0A`) magic bytes, returning `({String mimeType, String ext})` and throwing `Exception('Only JPG, JPEG and PNG image files are supported.')` for unsupported formats.
  - `uploadRegistrationDocument(...)`: Multipart `POST /api/v1/doctors/self-register/:id/documents/upload` with `x-registration-token` header and `documentType` field, returning `DoctorDocumentItem`.
  - `uploadRegistrationPhoto(...)`: Validates image format via `detectAllowedImageFormat` and sends multipart `POST /api/v1/doctors/self-register/:id/photo` with `x-registration-token` header, returning `DoctorProfile`.
  - `uploadDoctorPhoto(...)`: Validates image format via `detectAllowedImageFormat` and sends authenticated multipart `POST /api/v1/doctors/:id/photo` (`Authorization: Bearer`), returning `DoctorProfile`.
  - `fetchDocumentFileBytes(...)`: Sends authenticated `GET /api/v1/doctors/:id/documents/:docId/file` (with `?download=1` when `download: true`), returning `({Uint8List bytes, String mimeType})`.

All recent fixes (`PatientProfileScreen` Insurance `DRAFT` badge removal and `AppointmentDetailsScreen` authorized original-document preview) were preserved intact.

---

## 3. Flutter Analysis & Regression Test Results

- **Static Analysis (`flutter analyze lib/`):**
  - **0 compile errors** (`35` pre-existing warnings/infos only).
- **Widget & Unit Tests (`flutter test` across 5 suites):**
  - `test/insurance_badge_and_vault_preview_test.dart`: **PASSED** (all 3 tests)
  - `test/appointment_details_test.dart`: **PASSED**
  - `test/medical_document_viewer_test.dart`: **PASSED**
  - `test/doctor_profile_credentials_sync_test.dart`: **PASSED** (including `detectAllowedImageFormat` magic-byte checks and `360dp`/`393dp`/`412dp` responsive checks)
  - `test/professional_credentials_screen_test.dart`: **1 pre-existing matcher failure** (`27/28` passed overall) — `find.text('Upload Document')` matched 2 widgets (button + modal title).

---

## 4. Production ARM64 APK Build & Device Installation

- **Initial Build:** `flutter build apk --release --target-platform android-arm64 --dart-define=USE_LOCAL_BACKEND=false` succeeded (`41.5 MB`), targeting `https://careapi.vnvision.in/api/v1`.
  - Installing over the device's existing `versionCode 2001` returned `INSTALL_FAILED_VERSION_DOWNGRADE` because the default build number was `1`.
- **Upgraded Build:** Rebuilt with `--build-number=2002`:
  - `flutter build apk --release --target-platform android-arm64 --build-number=2002 --dart-define=USE_LOCAL_BACKEND=false`
  - **Result:** `√ Built build\app\outputs\flutter-apk\app-release.apk (41.5MB)`
- **Installation:** `adb -s 0025565BN000479 install -r build\app\outputs\flutter-apk\app-release.apk`
  - **Result:** `Performing Streamed Install: Success` (existing app data and authenticated session preserved).

---

## 5. Live Device Verification (`0025565BN000479`)

- Launched `com.careid.doctor` -> authenticated as `Dr. Victor Van Doom` (`Orthopedics`).
- Navigated to **Schedule → Biswaswagat Pradhan → View Details → Pre-authorized Vault Records**:
  - Verified all 4 shared records (`Clinical Visit Record`, `Clinical Optometric Record`, `Clinical Dental Record`, `Patient Medical Record`) display the trailing `Preview original document` eye icon (`doctor_vault_records.png`).
  - Verified production API calls for authorized document preview returned `200 OK`:
    - `GET /api/v1/medical-records/dca22d7d-1516-4f8c-a783-bad71c38b4da/attachments` -> `200` (`89 ms`)
    - `GET /api/v1/attachments/95a187df-5783-4363-8bc4-46cfe19fda02/download-url` -> `200` (`222 ms`)
- **Pending Live UI Walkthrough:**
  - `Patients → Patient Profile → Insurance` (`DRAFT` badge absence) and visual confirmation of the opened image/PDF viewer frame remain verified via automated widget tests and pending manual visual confirmation on the device.

---

## 6. Remaining Issues

- `test/professional_credentials_screen_test.dart` line 35 has a pre-existing strict `findsOneWidget` matcher on `'Upload Document'` where the updated UI renders two `'Upload Document'` labels (action button + modal header).
