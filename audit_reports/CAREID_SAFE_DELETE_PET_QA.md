# CareID — Safe Delete Pet Implementation & QA Report

**Date:** 2026-12-19  
**Target Device:** Physical Android Device `0025565BN000479`  
**Production API Target (APK):** `https://careapi.vnvision.in/api/v1` (`USE_LOCAL_BACKEND=false`)  
**Scope:** CareID Patient App (`D:\careid\CAREID_patient_app`) & Local Backend (`D:\careid\backend`)

---

## 1. Executive Summary

Implemented a safe **Delete Pet** flow in the CareID Patient App and audited the CareID Backend pet deletion path:

- **Patient App:** Added a full-width red outlined **Delete Pet** button at the bottom of `PetProfilePage` (Pet Details), backed by an explicit confirmation dialog (**Delete Pet?**) and `PetService.deletePet(petId)` (`DELETE /pets/:id`). Confirmed deletions return `true` to `PetRecordsPage` so the companion list and `Companions on File` count refresh immediately.
- **Backend Audit Finding (Critical):** The existing production `PetRepository.deletePet` executed a hard `prisma.pet.delete({ where: { id } })`, while `medical_records`, `pet_clinical_records`, `pet_vaccinations`, and `qr_codes` have `ON DELETE CASCADE` foreign keys referencing `pets(id)`. Deleting a pet with clinical records on the unpatched backend would cascade-delete its veterinary medical records and vaccinations.
- **Local Backend Fix (Not Yet Deployed to Production):** Replaced hard deletion with transactional soft-delete (`is_deleted = true`, `deleted_at = NOW()`) via an additive Prisma migration (`20261219100000_add_pet_soft_delete`), filtered deleted pets out of `findPets`, `findPetById`, and `PetPhotoService`, and revoked only `ACTIVE` `qr_codes` rows while preserving all clinical records, vaccinations, and appointments.

---

## 2. Files Modified & Added

### Backend (`D:\careid\backend`) — Local Only (Pending Production Deployment Approval)
- `prisma/schema.prisma` — Added `isDeleted Boolean @default(false) @map("is_deleted")`, `deletedAt DateTime? @map("deleted_at")`, and `@@index([isDeleted])` on `model Pet`.
- `prisma/migrations/20261219100000_add_pet_soft_delete/migration.sql` — Additive migration adding `is_deleted`, `deleted_at`, and `pets_is_deleted_idx`.
- `src/modules/pet/domain/entities/pet.entity.ts` — Added `isDeleted?: boolean` and `deletedAt?: Date | null`.
- `src/modules/pet/infrastructure/database/pet.repository.ts` — Filtered `!isDeleted` in `findPets` and `findPetById` (and fallback store); updated `deletePet(id)` to run a `$transaction` soft-deleting the `Pet` record and revoking `ACTIVE` `qrCode` rows without deleting clinical records.
- `src/modules/pet/application/use-cases/pet-photo.service.ts` — Treated `pet.isDeleted` as `NotFoundException('Pet not found')`.
- `src/modules/pet/tests/pet-delete-soft.spec.ts` (New) — Unit tests verifying soft-delete behavior and clinical data preservation.

### Patient App (`D:\careid\CAREID_patient_app`)
- `lib/features/pet/data/pet_service.dart` — Added `deletePet(String petId)` calling `DELETE /pets/${Uri.encodeComponent(trimmedId)}`.
- `lib/features/pet/presentation/pages/pet_profile_page.dart` — Added `deletePetOverride`, full-width red outlined `Delete Pet` button (`Key('pet_profile_delete_button')`), and `_confirmAndDeletePet()` confirmation dialog (`Key('delete_pet_cancel_button')`, `Key('delete_pet_confirm_button')`), popping `true` on success or displaying an error `SnackBar` on failure without optimistic removal.
- `lib/features/pet/presentation/pages/pet_records_page.dart` — Updated `_openPetProfile` to `await Navigator.push<bool>` and call `_loadPets()` when `result == true`.
- `test/safe_delete_pet_test.dart` (New) — Widget and flow tests covering button presence, confirmation dialog cancel/confirm, error handling, and list refresh.

---

## 3. Backend FK Cascade Audit & Clinical Data Preservation

Audited `pet.controller.ts` (`@Delete(':id')`), `pet.service.ts` (`deletePet`), `pet.repository.ts`, and `prisma/schema.prisma`:

- **Cascading FKs identified in schema:** `medical_records`, `pet_clinical_records`, `pet_vaccinations`, and `qr_codes` all declare `ON DELETE CASCADE` to `pets(id)`.
- **Preservation Strategy:**
  1. Never execute `prisma.pet.delete` for owner-initiated companion removal.
  2. Mark `pets.is_deleted = true` and `pets.deleted_at = <timestamp>` inside `prisma.$transaction`.
  3. Revoke active `qr_codes` (`status: 'ACTIVE'` -> revoked) so deleted pet QR shares can no longer be scanned.
  4. Leave all `medical_records`, `pet_clinical_records`, `pet_vaccinations`, documents, prescriptions, and appointments intact in PostgreSQL.

---

## 4. Automated Verification Results

### Backend (`D:\careid\backend`)
- `npx prisma generate`: **Succeeded**
- `npx jest src/modules/pet/tests/pet-delete-soft.spec.ts src/modules/pet/tests/pet-photo.service.spec.ts src/modules/pet/tests/pet.service.spec.ts src/modules/pet/tests/pet.repository.spec.ts`:
  - **4 suites passed, 41/41 tests passed**

### Patient App (`D:\careid\CAREID_patient_app`)
- `flutter analyze lib/features/pet/data/pet_service.dart lib/features/pet/presentation/pages/pet_profile_page.dart lib/features/pet/presentation/pages/pet_records_page.dart`:
  - **0 errors** (6 pre-existing warnings/info)
- `flutter test test/safe_delete_pet_test.dart test/pet_photo_record_count_duplicate_fix_test.dart`:
  - **12/12 tests passed**

---

## 5. Production APK Build & Physical Device QA (`0025565BN000479`)

- **APK Path:** `D:\careid\CAREID_patient_app\build\app\outputs\flutter-apk\app-release.apk`
- **Build Flags:** `--target-platform android-arm64 --build-number=7 --dart-define=USE_LOCAL_BACKEND=false`
- **APK Size:** `51.7MB`
- **Install Command:** `adb -s 0025565BN000479 install -r ...` -> `Success` (`versionCode=7`, `versionName=1.0.0`)
- **Live Device Verification (Non-Destructive):**
  - Opened Pet Details for `Test 1` (`Cat • Persian`) and verified the full-width red outlined **Delete Pet** button at the bottom of the screen (`[38,2200][1043,2308]`).
  - Tapped **Delete Pet** and verified the **Delete Pet?** confirmation dialog (`Are you sure you want to delete this pet profile? This action will remove the pet from your registered companions.`) with **Cancel** (`[439,1344][618,1456]`) and **Delete Pet** (`[636,1344][930,1456]`).
  - Tapped **Cancel** to preserve existing production pet data.
- **Screenshots Captured:**
  - `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\pet_details_delete_btn.png`
  - `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\delete_pet_dialog.png`

---

## 6. Production Deployment Dependency (Approval Required)

- **Current Production State:** `https://careapi.vnvision.in/api/v1` has **NOT** been modified and still runs the legacy `prisma.pet.delete` hard-delete implementation.
- **Action Required:** Before users delete any pet with linked clinical records on production, please approve deploying the local backend soft-delete changes and applying the additive `20261219100000_add_pet_soft_delete` migration to the production VPS (`161.97.89.183`).
