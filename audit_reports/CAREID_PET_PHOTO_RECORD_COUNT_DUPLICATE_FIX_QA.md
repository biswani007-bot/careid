# CareID — Pet Photo, Record Counts & Duplicate Prevention QA Report

**Date:** 2026-12-19  
**Scope:** CareID Patient App (`D:\careid\CAREID_patient_app`) & Local Backend (`D:\careid\backend`)  
**Target Device:** `0025565BN000479` (`com.example.care_id_doctor_app`)  
**Installed Version:** `versionCode=6`, `versionName=1.0.0` (`USE_LOCAL_BACKEND=false`)

---

## 1. Root Cause of Each Issue

1. **ISSUE 1 — Missing Pet Profile Photo Upload:**
   - `AddPetPage` (`add_pet_page.dart`) had no photo picker, `PetService` (`pet_service.dart`) had no photo upload endpoint, and `backend/prisma/schema.prisma` (`model Pet`) + `PetController` lacked a `photoKey` column and `/pets/:id/photo` endpoints.
2. **ISSUE 2 — `OWNERSHIP UNVERIFIED` Badge on Medical Records Card:**
   - `MedicalRecordsPage` (`medical_records_page.dart:537-539`) rendered `'OWNERSHIP UNVERIFIED'` as the card tag whenever `rec.isAmbiguousOwnership` was `true`.
3. **ISSUE 3 — Incorrect Record Counts on `My Health Records`:**
   - `HealthRecordsLandingPage` read `recordCounts` from `GET /patients/me/dashboard` (`backend/src/modules/patient/infrastructure/database/patient.repository.ts:323-396`), which:
     1. Omitted `petId: null` in `medicalRecord.findMany` (counting pet records when `familyMemberId === null`).
     2. Omitted prescriptions (`GET /patients/me/prescriptions`), referrals, and pending OCR uploads (`GET /ocr/jobs`), causing `Medical Records` to report `1` instead of `2`.
     3. Classified records using naive text heuristics (`text.includes('TOOTH')`) instead of the authoritative category endpoints (`GET /records/dental`, `GET /records/vision`), causing `Dental Records` to report `4` instead of `1`.
4. **ISSUE 4 — Duplicate Record Prevention Audit:**
   - Backend `OCRRepository.confirmPatientOcrRecordTransaction` is already idempotent when `attachment.medicalRecordId` is populated, and `ChooseRecordCategoryPage._handleConfirmAndSave` guards against double-taps with `_isSaving`.
   - Frontend list merging across `MedicalRecordsPage`, `DentalRecordsPage`, `VisionRecordsPage`, and `HealthRecordsLandingPage` was unified under one canonical `HealthRecordsService.mergeAndDeduplicateRecords(...)` helper that deduplicates strictly by canonical `record.id`, `ocrJobId`, `publishedMedicalRecordId`, and `attachment.id` (never by title, date, or category).

---

## 2. Files Modified

### Patient App (`D:\careid\CAREID_patient_app`)
1. `lib/features/pet/data/pet_service.dart` — Added `maxPhotoBytes`, `normalizePhotoMime`, and `uploadPetPhoto` (`PUT /pets/:id/photo`).
2. `lib/features/pet/presentation/pages/add_pet_page.dart` — Added optional circular Pet Profile Photo picker (Camera / Gallery, Change / Remove, JPG/PNG/WebP & 5 MiB validation) and post-registration `uploadPetPhoto` call.
3. `lib/features/pet/presentation/pages/pet_records_page.dart` — Updated Pet Management cards to render `CareIDAvatarImage(avatarUrl: pet['photoUrl'])` with existing paw icon fallback.
4. `lib/features/pet/presentation/pages/pet_profile_page.dart` — Updated Pet Details header to render `CareIDAvatarImage(avatarUrl: _pet['photoUrl'])` with existing paw icon fallback.
5. `lib/features/records/data/health_records_service.dart` — Added `mergeAndDeduplicateRecords(...)` and `fetchConsistentSelfRecordCounts(...)`.
6. `lib/features/profile/data/demo_patient_profile_store.dart` — Added `updateRecordCounts(...)` and prevented stale dashboard `recordCounts` from overwriting resolved counts.
7. `lib/features/records/presentation/pages/health_records_landing_page.dart` — Wired `_refreshConsistentRecordCounts()` on `initState`, `recordsTick`, and navigation return from Medical/Dental/Vision screens.
8. `lib/features/records/presentation/pages/medical_records_page.dart` — Removed `'OWNERSHIP UNVERIFIED'` badge (`tag: rec.category.toUpperCase()`), reused `mergeAndDeduplicateRecords`, and synced `medical` count to `DemoPatientProfileStore`.
9. `lib/features/records/presentation/pages/dental_records_page.dart` — Synced `dental` count to `DemoPatientProfileStore`.
10. `lib/features/records/presentation/pages/vision_records_page.dart` — Synced `vision` count to `DemoPatientProfileStore`.
11. `test/pet_photo_record_count_duplicate_fix_test.dart` *(New)* — Added regression tests covering Items 1–14.

### Backend (`D:\careid\backend` — Local Only, Not Deployed to Production)
1. `prisma/schema.prisma` — Added `photoKey String? @map("photo_key")` to `model Pet` and regenerated Prisma Client.
2. `src/modules/pet/domain/entities/pet.entity.ts` & `src/modules/pet/infrastructure/database/pet.repository.ts` — Mapped `photoKey` and `photoUrl` (`/api/v1/pets/:id/photo`).
3. `src/modules/pet/application/use-cases/pet-photo.service.ts` *(New)* — Authenticated pet photo upload/retrieve/remove with `ownerUserId` ownership check, 5 MiB limit, and `validateImageBuffer` completeness validation.
4. `src/modules/pet/presentation/controllers/pet.controller.ts` & `src/modules/pet/pet.module.ts` — Added `PUT /pets/:id/photo`, `GET /pets/:id/photo`, `DELETE /pets/:id/photo`.
5. `src/modules/pet/tests/pet-photo.service.spec.ts` *(New)* — Unit tests for ownership, size/format validation, and 404 handling.
6. `src/modules/patient/infrastructure/database/patient.repository.ts` — Added `petId: null` to `getDashboardAggregates` `medicalRecord.findMany` to isolate `PET` records from human dashboard counts.

---

## 3. Before / After Record Counts (Live Device Verification)

| Screen / Card | Before | After |
| :--- | :---: | :---: |
| **My Health Records — Total Records** | `6` | `4` |
| **My Health Records — Medical Records** | `1` | `2` |
| **Inside Medical Records** | `2` | `2` |
| **My Health Records — Dental Records** | `4` | `1` |
| **My Health Records — Vision Records** | `—` | `1` |

---

## 4. Test Results

- **`flutter analyze` (all 10 modified Patient App files):** **0 errors** (38 pre-existing warnings/info lints).
- **Flutter Regression Tests:**  
  `flutter test test/pet_photo_record_count_duplicate_fix_test.dart test/medical_records_direct_upload_nav_test.dart test/pet_record_save_regression_test.dart` -> **14/14 passed**.
- **Backend Pet Tests:**  
  `npx jest src/modules/pet/tests/pet-photo.service.spec.ts src/modules/pet/tests/pet.service.spec.ts src/modules/pet/tests/pet.repository.spec.ts` -> **38/38 passed** (3 suites).
- *(Unrelated existing failure)* `src/modules/patient/tests/patient.controller.spec.ts` failed (`4/4`) due to missing `NearbyHospitalsService` mock provider in that spec.

---

## 5. APK Build & Physical Device Verification

- **Build:** `flutter build apk --release --target-platform android-arm64 --build-number=6 --dart-define=USE_LOCAL_BACKEND=false` -> `app-release.apk` (`51.7MB`), exited `0`.
- **In-Place Install on `0025565BN000479`:** `adb install -r` -> `Success` (`versionCode=6`, `versionName=1.0.0`, app data preserved).
- **Device Screenshots:**
  - Consistent counts on `My Health Records`: `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\my_health_records_counts.png`
  - `Medical Records` with `OWNERSHIP UNVERIFIED` removed (`PRESCRIPTION` shown) & count `2`: `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\medical_records_no_badge.png`
  - `Add Companion` with optional Pet Profile Photo picker: `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\add_pet_photo_picker.png`

---

## 6. Remaining Production Backend Dependency

- Issues 2, 3, and 4 are fully live and verified on the physical device against production (`https://careapi.vnvision.in/api/v1`).
- **Issue 1 Backend Dependency:** The new `PUT/GET/DELETE /api/v1/pets/:id/photo` endpoints and `pets.photo_key` Prisma column were implemented and tested **locally** (`D:\careid\backend`), and have **not** been deployed or migrated on production (`161.97.89.183`). Until deployed, the Patient App gracefully registers pets without failing and falls back to the paw icon when no photo URL is returned.
