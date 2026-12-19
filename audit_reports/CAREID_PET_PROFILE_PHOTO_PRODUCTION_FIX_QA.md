# CareID — Pet Profile Photo Production Fix & QA Report

**Date:** 2026-12-19  
**Production API:** `https://careapi.vnvision.in/api/v1` (`careid-backend`, `pid 195332`, `online`)  
**Physical Android Device:** `0025565BN000479` (`com.example.care_id_doctor_app`, `versionCode=8`, `USE_LOCAL_BACKEND=false`)  
**Status:** **FIXED, DEPLOYED & VERIFIED**

---

## 1. Root Cause

1. **Backend DTO Mapping Omission (`PetService.mapPetToDto` & `PetResponseDto`):**
   - `PetRepository.mapPrismaPet` populated `photoKey` and `photoUrl` (`/api/v1/pets/:id/photo`), and `PetPhotoService` persisted uploaded photos to `data/uploads/pet-photos/<key>` and `pets.photo_key`.
   - However, `PetService.mapPetToDto` did **not** include `photoUrl` in the returned `PetResponseDto`, so `GET /api/v1/pets` and `GET /api/v1/pets/:id` always omitted `photoUrl` (`null` on the client).
   - Database inspection confirmed `Test` (`5b2efce5-cb54-444b-8ab4-2105d34f5846`) already had `photo_key = 5b2efce5-cb54-444b-8ab4-2105d34f5846-fa83a960-61f7-4948-92a1-c95abcc20405.png` and its `104409`-byte PNG file on disk, while `Meow` (`34e35f60-e231-4f10-9d7b-43f93b80fc9c`) had `photo_key = NULL` (so `Meow` showing the default paw icon is expected).
2. **Image Cache Busting & Existing Pet Photo Update Gap:**
   - Replaced photos reused `/api/v1/pets/:id/photo` without a version query parameter, risking stale `Image.network` caching.
   - `PetProfilePage` (`Edit Pet Details`) had no UI to add, update, or remove a photo for an existing pet, and did not signal `_hasChanges` back to `PetRecordsPage` on pop.

---

## 2. Files Modified

### Backend (`D:\careid\backend`)
- `src/modules/pet/presentation/dto/pet.dto.ts` — Added `@ApiPropertyOptional({ nullable: true }) photoUrl?: string | null;` to `PetResponseDto`.
- `src/modules/pet/application/use-cases/pet.service.ts` — Included `photoUrl: p.photoUrl ?? null` in `mapPetToDto`.
- `src/modules/pet/infrastructure/database/pet.repository.ts` — Appended `?v=${encodeURIComponent(p.photoKey)}` to `photoUrl` in `mapPrismaPet` for automatic cache-busting on photo replacement.
- `src/modules/pet/application/use-cases/pet-photo.service.ts` — Appended `?v=${encodeURIComponent(key)}` to `photoUrl` in `response`.
- `src/modules/pet/tests/pet-delete-soft.spec.ts` — Added DTO `photoUrl` preservation test for `getPets` and `getPetById`.

### Patient App (`D:\careid\CAREID_patient_app`)
- `lib/core/widgets/care_id_avatar_image.dart` — Added `key: ValueKey(...)` on `Image.network` (preserving `Authorization: Bearer <token>` headers and paw/avatar fallback).
- `lib/features/pet/data/pet_service.dart` — Added `deletePetPhoto(String petId)` calling `DELETE /pets/:id/photo`.
- `lib/features/pet/presentation/pages/pet_profile_page.dart` — Added Gallery/Camera/Remove pet photo controls in **Edit Pet Details**, `PopScope` returning `_hasChanges` so `PetRecordsPage` refreshes on return, and test overrides (`testPhotoPicker`, `updatePetOverride`, `uploadPetPhotoOverride`, `deletePetPhotoOverride`).
- `test/pet_profile_photo_flow_test.dart` (New) — Widget tests verifying authenticated `CareIDAvatarImage` headers/keying and `PetProfilePage` photo update flow.

---

## 3. Production Deployment & Backups

- **Fresh PostgreSQL 18 Backup:** `/root/careid_backups/careid_db_pet_photo_20261219_103938.sql.gz` (`5.4M`, `gzip -t` passed)
- **Pet Photo Storage Backup:** `/root/careid_backups/careid_pet_photos_20261219_103938.tar.gz` (`88K`, `gzip -t` passed)
- **Build & Restart:** Uploaded only the 4 modified backend files, ran `npm run build` (`0` errors) and `pm2 restart careid-backend --update-env` (`pid 195332`, `online`).
- **API Health:** `GET https://careapi.vnvision.in/api/v1/health` → **HTTP 200**.

---

## 4. Automated Test Results

- **Backend Jest (`D:\careid\backend`):**
  `npx jest src/modules/pet/tests/pet-delete-soft.spec.ts src/modules/pet/tests/pet-photo.service.spec.ts src/modules/pet/tests/pet.service.spec.ts src/modules/pet/tests/pet.repository.spec.ts`
  - **4 suites passed, 44/44 tests passed**
- **Flutter Analyze (`D:\careid\CAREID_patient_app`):**
  `flutter analyze lib/core/widgets/care_id_avatar_image.dart lib/features/pet/data/pet_service.dart lib/features/pet/presentation/pages/pet_profile_page.dart test/pet_profile_photo_flow_test.dart`
  - **0 errors** (3 pre-existing info/warnings)
- **Flutter Tests (`D:\careid\CAREID_patient_app`):**
  `flutter test test/pet_profile_photo_flow_test.dart test/safe_delete_pet_test.dart test/pet_photo_record_count_duplicate_fix_test.dart`
  - **14/14 tests passed**

---

## 5. Physical Device Verification (`0025565BN000479`)

- Built `D:\careid\CAREID_patient_app\build\app\outputs\flutter-apk\app-release.apk` (`51.7MB`, `--target-platform android-arm64 --build-number=8 --dart-define=USE_LOCAL_BACKEND=false`) and installed via `adb -s 0025565BN000479 install -r`.
- **Pet Management:** `Test` renders its uploaded `.png` profile photo; `Meow` (`photo_key = NULL`) displays the default paw icon.
  - Screenshot: `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\pet_mgmt_photo_fixed.png`
- **Pet Details (`Test`):** Uploaded `.png` photo renders in the Pet Details header card.
  - Screenshot: `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\pet_details_photo_fixed.png`
- **App Restart Persistence:** Force-stopped (`am force-stop`) and relaunched the app; `Test`'s photo remained visible in Pet Management.
  - Screenshot: `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\pet_mgmt_after_restart.png`

---

## 6. Remaining Limitations

- Existing production pet photos (`Test`) and `Meow` (`NULL`) were not modified during live device QA per non-destructive rules; photo replacement/removal in **Edit Pet Details** was verified via automated widget tests (`test/pet_profile_photo_flow_test.dart`) and backend `PetPhotoService` tests (`pet-photo.service.spec.ts`).
