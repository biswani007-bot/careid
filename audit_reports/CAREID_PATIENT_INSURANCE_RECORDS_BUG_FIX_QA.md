# CareID Patient App — Insurance, Profile & Records Bug Fix QA Report

**Date:** 2026-12-17  
**Environment:** Local Integration (`http://127.0.0.1:3001/api/v1`, `careid-integration-backend`, `careid-integration-postgres`)  
**Physical Device:** Android `0025565BN000479` (`com.example.care_id_doctor_app`, coexisting with Doctor App `com.careid.doctor`)  
**Evidence Directory:** `D:\careid\audit_reports\evidence\patient_insurance_records_fix\`

---

## Summary Table

| Task | Description | Status | Verification Method |
|---|---|---|---|
| **1** | Direct device camera during insurance signup (`AddInsurancePage` -> `Open Camera`) | **PASS (Code + Widget Test)** | Replaced `AppRoutes.insuranceCameraCapture` push with direct `DocumentPickerHelper.instance.captureFromCamera(...)` -> `AppRoutes.capturedDocumentPreview`; verified in `insurance_profile_records_fix_test.dart`. |
| **2** | Insurance save navigation (`AddInsurancePage` -> `Your Privacy & Consents` Step 5 of 6) | **PASS (Code + Widget Test)** | Verified `result['saved'] == true` reloads `DemoPatientProfileStore` and navigates directly to `AppRoutes.privacyConsents`, preserving `Skip` (`"I'll do this later"`). |
| **3** | Fix duplicate clinical records (1 upload -> 1 canonical record) | **PASS (Code + Backend Test)** | Updated `ChooseRecordCategoryPage` to call `POST /ocr/jobs/:id/reevaluate-subject` and update the existing canonical `medicalRecordId` instead of re-uploading `fileBytes` via `uploadRecordDirect`. |
| **4** | Correct medical record dates (use extracted `documentDate` / `serviceDate` at noon UTC) | **PASS (Backend + PostgreSQL Verified)** | Updated `ocr.repository.ts` & `direct-report.service.ts`; rebuilt `careid-integration-backend`; verified `POST /records/upload` with `serviceDate: '2025-09-14'` persisted `medical_encounters.encounter_date = 2025-09-14 00:00:00` (not `2026-12-17`). |
| **5** | Fix Add Record (`+`) FAB position at `360dp`, `393dp`, `412dp` | **PASS (Device + Widget Test)** | Fixed `Stack(fit: StackFit.expand)` and header `Expanded`/`Flexible` overflow in `MedicalRecordsPage`, `DentalRecordsPage`, and `VisionRecordsPage`; verified `9/9` layout tests + physical device screenshots (`03_medical_records.png`, `05_dental_records.png`, `07_vision_records.png`). |
| **6** | Functional Medical, Dental & Vision filters (`tune_rounded`) | **PASS (Device + Widget Test)** | Created `records_filter_modal.dart` (`All`, `OCR Reviewed`, `Awaiting Review`, `Verified`, `Newest First` / `Oldest First`, `Clear Filters`); verified live on `0025565BN000479` (`04_medical_filter_modal.png`, `04b_medical_filtered.png`). |
| **7** | Vision Records `+` FAB opens `Upload Record` with Vision preselected | **PASS (Device Verified)** | Updated `vision_records_fab` to push `AppRoutes.uploadMedicalRecord` (`{'category': 'VISION'}`) and refresh on return; verified live on `0025565BN000479` (`08_vision_fab_upload.png`). |
| **8** | Remove `Doctor's Observations` from Dental & Vision Record Details | **PASS (Widget Test)** | Removed `_buildDoctorObservationsCard()` from `DentalRecordDetailPage` and `VisionRecordDetailPage`; verified in `insurance_profile_records_fix_test.dart`. |
| **9** | Hide `Insurance` (`Pending Verification`) summary card from Patient Profile | **PASS (Device + Widget Test)** | Removed `Insurance` card from `ProfileSettingsHubPage._buildQuickHealthSummaryRow()`; verified live on `0025565BN000479` (`01_profile_hub.png`). |
| **10** | Hide `Policy Status: DRAFT` banner & redundant `DRAFT` badge; accurate unverified copy | **PASS (Widget Test)** | Updated `InsuranceCardDetailsPage` to hide `DRAFT` banner/badge while preserving `Document OCR: Approved` and unverified explanation copy; verified in `insurance_profile_records_fix_test.dart`. |

---

## Modified Files

### Patient App (`D:\careid\CAREID_patient_app`)
- `lib/features/onboarding/presentation/pages/add_insurance_page.dart`
- `lib/features/records/presentation/pages/choose_record_category_page.dart`
- `lib/features/records/presentation/widgets/records_filter_modal.dart` *(new)*
- `lib/features/records/presentation/pages/medical_records_page.dart`
- `lib/features/records/presentation/pages/dental_records_page.dart`
- `lib/features/records/presentation/pages/vision_records_page.dart`
- `lib/features/records/presentation/pages/dental_record_detail_page.dart`
- `lib/features/records/presentation/pages/vision_record_detail_page.dart`
- `lib/features/profile/presentation/pages/profile_settings_hub_page.dart`
- `lib/features/insurance/presentation/pages/insurance_card_details_page.dart`
- `test/insurance_profile_records_fix_test.dart` *(new)*

### Backend (`D:\careid\backend`)
- `src/modules/ocr/infrastructure/database/ocr.repository.ts`
- `src/modules/medical-record/application/use-cases/direct-report.service.ts`

---

## Automated Test & Build Results

- **Flutter Analyze (`flutter analyze --no-fatal-infos --no-fatal-warnings`):** `0` errors in `lib/` and `0` errors in `test/insurance_profile_records_fix_test.dart` (1 pre-existing error in `test/features/insurance/treatment_offer_flow_test.dart:11:7`).
- **Flutter Regression Suite (`flutter test test/insurance_profile_records_fix_test.dart`):** `15/15` tests passed.
- **Flutter APK Build (`flutter build apk --debug --dart-define=USE_LOCAL_BACKEND=true`):** Succeeded (`build\app\outputs\flutter-apk\app-debug.apk`).
- **Backend Jest:** `ocr.service.spec.ts` passed (`PASS`); `medical-record.service.spec.ts` 32/33 passed (1 pre-existing `PET` association failure).

---

## Live Backend & Physical Device Verification Evidence

- **PostgreSQL `encounter_date` check:** Synthetic patient `a3a22e63-1699-48da-9583-3dbb674dd418` uploaded `test_vision.png` with `serviceDate = '2025-09-14'`; `medical_encounters` row `a1801624-32e3-4945-9f9b-dea1fb45ae3f` recorded `encounter_date = 2025-09-14 00:00:00`.
- **Screenshots (`D:\careid\audit_reports\evidence\patient_insurance_records_fix\`):**
  - `01_profile_hub.png` — Profile Hub without Insurance summary card.
  - `03_medical_records.png` — Medical Records with `+` FAB anchored bottom-right.
  - `04_medical_filter_modal.png` — `Filter & Sort Records` bottom sheet.
  - `04b_medical_filtered.png` — Active `OCR Reviewed` filter showing only `OCR Reviewed` record.
  - `05_dental_records.png` — Dental Records with `+` FAB anchored bottom-right.
  - `07_vision_records.png` — Vision Records with `+` FAB anchored bottom-right.
  - `08_vision_fab_upload.png` — `Upload Record` opened directly from Vision `+` FAB with `Vision Record` preselected.
