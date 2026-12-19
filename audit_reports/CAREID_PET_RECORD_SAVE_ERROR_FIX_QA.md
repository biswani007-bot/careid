# CareID — Pet Medical Record Save Error Fix QA Report

**Date:** 2026-12-19  
**Scope:** CareID Patient App (`D:\careid\CAREID_patient_app`)  
**Target Device:** `0025565BN000479` (`com.example.care_id_doctor_app`)  
**Target API:** Production (`https://careapi.vnvision.in/api/v1`, `USE_LOCAL_BACKEND=false`)

---

## 1. Root Cause

In `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\choose_record_category_page.dart` (`_handleConfirmAndSave`), when `ocrJobId` was present:
1. The Patient App first called `POST /api/v1/ocr/jobs/:ocrJobId/reevaluate-subject` with `confirmSave: true`, `recipientType: 'PET'`, `petId`, `category`, `subCategory`, `title`, `serviceDate`, `providerName`, `facilityName`, and `clinicalNotes`. This call already validated pet ownership and persisted the canonical `MedicalRecord` with `petId` and its linked `MedicalAttachment`.
2. Immediately afterward, the Patient App called `HealthRecordsService.instance.updateRecord` (`PUT /api/v1/records/:canonicalRecordId`) with `petId` (and `familyMemberId` when present).
3. The backend's global `ValidationPipe` (`whitelist: true, forbidNonWhitelisted: true`) rejected `PUT /api/v1/records/:id` against `UpdateMedicalRecordDto` with HTTP `400`: `property petId should not exist`.

---

## 2. Files Changed

1. **`D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\choose_record_category_page.dart`**
   - In `_handleConfirmAndSave` (lines `335–374`), set `response = reevalRes;` directly after `POST /ocr/jobs/:ocrJobId/reevaluate-subject`.
   - Removed the redundant `PUT /records/:id` call when `reevaluate-subject` already persisted all fields, and removed `petId`, `familyMemberId`, `title`, `category`, `subCategory`, and `clinicalNotes` from any follow-up `updateRecord` call.
   - Only if `reevalRes.isSuccess` AND `documentedDiagnosis` (`chiefComplaint`) is non-empty AND `canonicalRecordId` is available, performs an optional `PUT /records/:id` with `{'chiefComplaint': documentedDiagnosis}` inside a `try/catch` so an optional follow-up error never fails an already-succeeded save.
   - If `reevalRes.isSuccess` is `false`, `PUT /records/:id` is never called and the actual `reevaluate-subject` error is surfaced.

2. **`D:\careid\CAREID_patient_app\test\pet_record_save_regression_test.dart`** *(New)*
   - Verifies PET OCR save completes via `POST /ocr/jobs/:id/reevaluate-subject` (`confirmSave: true`, `recipientType: 'PET'`, `petId: 'pet-1'`) without calling `PUT /records/:id`.
   - Verifies PET OCR save with `documentedDiagnosis` sends only `{'chiefComplaint': ...}` (no `petId`, no `familyMemberId`) and still succeeds even if the optional `PUT /records/:id` returns HTTP 500.
   - Verifies `FAMILY_MEMBER` OCR save does not send `familyMemberId` or `petId` to `PUT /records/:id`.
   - Verifies `reevaluate-subject` HTTP 403 ownership failure surfaces the error without calling `PUT /records/:id`.

---

## 3. Static Analysis & Tests

- **`flutter analyze lib/features/records/presentation/pages/choose_record_category_page.dart`:**
  - **0 errors**, 4 pre-existing `info` lints (`use_null_aware_elements`).
- **`flutter test test/pet_record_save_regression_test.dart`:**
  - **4/4 tests passed.**
- **Full `flutter test` (`task-83752`):**
  - Reached `+81 -9` (9 pre-existing failures in unrelated/stale tests such as `patient_record_category_mapping_test.dart`) and stalled for >4m20s inside `test/e2e/tier3_cross_feature_test.dart`, so the run was terminated at 300s.

---

## 4. APK Build & Device Installation

- **Build Command:**  
  `flutter build apk --release --target-platform android-arm64 --dart-define=USE_LOCAL_BACKEND=false --build-number=2`
- **Output:** `D:\careid\CAREID_patient_app\build\app\outputs\flutter-apk\app-release.apk` (`51.6MB`), exited `0`.
- **In-Place Installation:**  
  `adb -s 0025565BN000479 install -r D:\careid\CAREID_patient_app\build\app\outputs\flutter-apk\app-release.apk` -> `Success`.
- **Installed Package State:** `versionCode=2`, `versionName=1.0.0` (upgraded in-place from `versionCode=1` without uninstalling or clearing app data).

---

## 5. Live Device Verification

- Launched `com.example.care_id_doctor_app` on `0025565BN000479`; app opened into the authenticated Home screen and navigated to **Pet Management** (`Roxy`, `DOG`, `Rot/W • FEMALE • 35 kg`).
- **Stopped prior to uploading/confirming a new record on production:** Per task constraint (*"If live verification requires creating production clinical data, stop and request approval instead"*), live end-to-end upload + `Confirm & Save` against `https://careapi.vnvision.in/api/v1` was not executed without explicit user approval to create a production pet medical record on `Roxy`.
