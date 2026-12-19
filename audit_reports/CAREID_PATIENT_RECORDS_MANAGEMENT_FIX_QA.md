# CareID Patient App — Records Management Fixes & Production Release QA Report

**Date:** 2026-12-18  
**Project:** `D:\careid\CAREID_patient_app`  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Device:** `0025565BN000479` (`A001T`, `arm64-v8a`)  
**Package ID:** `com.example.care_id_doctor_app`

---

## A. Implementation Summary

### Modified Files (`D:\careid\CAREID_patient_app`)
1. `lib/features/records/presentation/pages/record_details_hub_page.dart`:
   - Renamed `'Family Health Records'` → `'Family Management'` (card title + watermark/image branch).
   - Renamed `'Pet Records'` → `'Pet Management'`.
2. `lib/features/pet/presentation/pages/pet_records_page.dart`:
   - Renamed header `'Pet Records'` → `'Pet Management'`.
3. `lib/features/records/data/health_records_service.dart`:
   - Added persisted `SharedPreferences` deleted-record ID tracking (`careid_deleted_record_ids`) and immediate cache eviction in `deleteRecord()` on confirmed `DELETE /records/:id` success.
   - Filtered deleted record IDs in `getCachedRecords()` and exposed `isRecordDeleted()` / `markRecordDeletedLocally()`.
4. `lib/features/records/presentation/pages/medical_records_page.dart`:
   - Fixed `_mergeAndSortMedicalRecords()` so OCR jobs with a non-empty `publishedMedicalRecordId` that is missing from `baseRecords` (when `baseRecordsLoaded == true`) or marked deleted are **never** re-synthesized into Recent History.
   - Updated `_handleDeleteRecord()` to immediately update `setCachedMedicalRecords()`, refresh `DemoPatientProfileStore.instance.loadFromBackend()`, notify `AppDataSyncManager.instance.notifyRecordsUpdated()`, and reload `_loadRecords()`.
5. `lib/features/records/presentation/pages/dental_records_page.dart`:
   - Changed `+` FAB `onTap` from `_showNewRecordModal` to `_navigateToUploadDentalRecord()`, opening `AppRoutes.uploadMedicalRecord` directly with `{'category': 'DENTAL', 'subCategory': 'Lab Report'}` and refreshing `_loadRecords()` on return (preserving `_showNewRecordModal` in the file).
   - Applied the same deleted `publishedMedicalRecordId` guard in `_mergeAndSort()`.
6. `lib/features/records/presentation/pages/vision_records_page.dart`:
   - Applied the same deleted `publishedMedicalRecordId` guard in `_mergeAndSort()`.
7. `lib/features/records/presentation/pages/upload_medical_record_page.dart`:
   - Hid `'PDF / DICOM'` from `_buildDocumentSourceSection()` while preserving all underlying PDF/DICOM handlers, routes, and OCR services untouched.
8. `test/records_management_fixes_test.dart` (new):
   - Added unit and widget tests for Tasks 1–6.

### Preserved
- Existing OCR engine, OCR API, extraction logic, prompts, models, and processing pipeline.
- Existing Doctor App, Doctor Web, Admin Web, and backend (no backend edits or deployments made).

---

## B. Medical Record Deletion

- **Root Cause:** `HealthRecordsService.deleteRecord(rec.id)` calls `DELETE /api/v1/records/:id` (backend `MedicalRecordService.softDeleteRecord` sets `isDeleted = true` and logs `SOFT_DELETED` in audit logs, preserving clinical provenance and blocking doctor-authored/verified/archived deletion). However, `GET /api/v1/ocr/jobs` (`getMyOcrUploads()`) still returned OCR jobs with `publishedMedicalRecordId` pointing to the soft-deleted `MedicalRecord`. When `getRecords()` excluded the deleted record, `MedicalRecordsPage._mergeAndSortMedicalRecords()` saw `!existingRecordIds.contains(pubId)` and re-added the deleted record from `ocrJobs` into Recent History and `_backendRecords`, keeping `Total Records` unchanged and causing the record to reappear after refresh/reopen.
- **Fix:**
  - Any OCR job whose `publishedMedicalRecordId` is non-empty and absent from a successful `getRecords()` response (or present in `_deletedRecordIds`) is skipped during merge in Medical, Dental, and Vision vaults.
  - `deleteRecord()` evicts the deleted ID from all cached lists and persists it in `SharedPreferences` (`careid_deleted_record_ids`) only after confirmed backend `isSuccess`, updating `DemoPatientProfileStore` and `Total Records` (`4 → 3`).
- **Tests:** `records_management_fixes_test.dart` + `record_delete_ui_test.dart` (`8/8` combined targeted tests passed).

---

## C. Dental Upload

- Tapping `+` on `DentalRecordsPage` now navigates directly to `UploadMedicalRecordPage` with `category: 'DENTAL'` and `subCategory: 'Lab Report'` preselected, skipping the `Add Dental Record` bottom sheet.
- Uses the existing `UploadMedicalRecordPage` → `OcrProcessingReportPage` → `ReviewHealthRecordPage` → `DentalRecordsPage` workflow without modifying OCR logic.
- Verified via widget test that `Add Dental Record` is absent, `Upload Record` and `Dental Record` are shown, and `DentalRecordsPage` reloads on return.

---

## D. UI Changes

- **Record Details Hub:** `Family Health Records` → `Family Management`; `Pet Records` → `Pet Management` (with `Pet Management` header on `PetRecordsPage`).
- **Upload Record:** `PDF / DICOM` hidden from Document Source; `Scan Camera` and `Gallery` remain visible and functional.

---

## E. Build and Installation

- **Production API Check:** `HAS_PROD_API=True` (`https://careapi.vnvision.in/api/v1` verified inside `lib/arm64-v8a/libapp.so`).
- **Flutter Analysis (`flutter analyze lib/`):** `0` errors (`627` pre-existing warnings/infos).
- **Targeted Tests (`flutter test test/records_management_fixes_test.dart test/record_delete_ui_test.dart test/api_constants_test.dart`):** `8/8` passed.
- **APK Path:** `D:\careid\release_builds\patient_app\CareID_Patient_ARM64_Release.apk`
- **APK Size:** `53,955,549` bytes (`51.46 MiB`)
- **APK SHA-256:** `7DAD787AAEDB3C0BC8A410BCC4318914F59D645EF7C63040A1178B58D2AF8C4D`
- **Device Installation (`0025565BN000479`):** `adb install -r` succeeded (`Performing Streamed Install` / `Success`) preserving app data and release signing certificate.
- **App Launch:** Launched `com.example.care_id_doctor_app/.MainActivity`; screenshot saved to `D:\careid\audit_reports\patient_records_fix_launch.png`.

---

## F. Remaining Issues

- **Authenticated End-to-End Live Deletion & Dental OCR Upload on Device:** Pending manual login with a real Patient OTP on `0025565BN000479` (no production patient records were deleted or uploaded during automated QA).
- **Pre-existing Analyzer Error in Unrelated Test:** `test/features/insurance/treatment_offer_flow_test.dart:11:7` (unchanged per task scope).
