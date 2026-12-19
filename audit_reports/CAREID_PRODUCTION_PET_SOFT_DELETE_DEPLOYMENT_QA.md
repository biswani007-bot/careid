# CareID — Production Pet Soft-Delete Deployment & QA Report

**Date:** 2026-12-19  
**Production VPS:** `161.97.89.183` (`vmi2673411`, `/www/wwwroot/careid/backend`)  
**PM2 Process:** `careid-backend` (`pid 192809`, `online`)  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Android Device:** `0025565BN000479`  
**Status:** **DEPLOYED & VERIFIED**

---

## 1. Root Cause of Previous Prisma Migration Conflict (`P3018`)

- `/www/wwwroot/careid/backend/prisma.config.ts` reads `process.env.DATABASE_URL` with a fallback to `'postgresql://postgres:postgres@127.0.0.1:5432/hvapi_db?schema=public'` and does not load `.env`.
- Running `npx prisma migrate deploy` without exporting `DATABASE_URL` from `.env` targeted the legacy `hvapi_db` database instead of CareID's actual production database (`careid` in `.env`), triggering `P3018` on `20261124140000_dynamic_clinical_practice_types`.
- **Resolution:** Targeted the `.env` `careid` database explicitly (`DATABASE_URL="$DB_URL"`), applied only `20261219100000_add_pet_soft_delete/migration.sql` inside a PostgreSQL single transaction, and registered only `20261219100000_add_pet_soft_delete` via `npx prisma migrate resolve --applied 20261219100000_add_pet_soft_delete`. No historical migrations were replayed or modified, and `hvapi_db` was left untouched.

---

## 2. Backups Created & Verified

All backups are stored on the production VPS under `/root/careid_backups/` (existing backups preserved):
- **Fresh PostgreSQL 18 Backup:** `/root/careid_backups/careid_db_soft_delete_20261219_101143.sql.gz` (`5.4M`, `gzip -t` passed)
- **Backend Code & Data Backup:** `/root/careid_backups/careid_backend_soft_delete_20261219_101143.tar.gz` (`74M`, `gzip -t` passed)
- **Pet Photo Storage (`data/uploads/pet-photos`):** Verified not yet created on disk (no uploaded pet photo files present; route active and protected).

---

## 3. Migration & Schema Verification (`20261219100000_add_pet_soft_delete`)

Applied `prisma/migrations/20261219100000_add_pet_soft_delete/migration.sql` in a single PostgreSQL transaction on database `careid`:
- `pets.is_deleted`: `boolean NOT NULL DEFAULT false`
- `pets.deleted_at`: `timestamp(3) without time zone` (nullable)
- Index: `"pets_is_deleted_idx" btree (is_deleted)`
- Registered in `careid._prisma_migrations`: `20261219100000_add_pet_soft_delete` (`finished_at = 2026-12-19 10:12:51.247955+05:30`, `rolled_back_at = NULL`).

---

## 4. Backend Deployment, PM2 & API Health

Deployed only the approved Pet Soft Delete files to `/www/wwwroot/careid/backend`:
- `prisma/schema.prisma`
- `prisma/migrations/20261219100000_add_pet_soft_delete/migration.sql`
- `src/modules/pet/domain/entities/pet.entity.ts`
- `src/modules/pet/infrastructure/database/pet.repository.ts` (including `isDeleted: false` in `findPets`, `findPetsForVeterinarian`, `findPetById`, and `$transaction` soft-delete in `deletePet`)
- `src/modules/pet/application/use-cases/pet-photo.service.ts` (rejects soft-deleted pets with `NotFoundException('Pet not found')` while preserving photo retrieval/upload for active pets)
- `src/modules/pet/tests/pet-delete-soft.spec.ts`

Executed on VPS:
- `DATABASE_URL="$DB_URL" npx prisma generate` -> **Generated Prisma Client (v7.10.1)**
- `npm run build` (`nest build`) -> **Succeeded (0 errors)**
- `pm2 restart careid-backend --update-env` -> **`careid-backend` online (`pid 192809`)**

Live Production Endpoint Checks:
- `GET https://careapi.vnvision.in/api/v1/health` -> **HTTP 200** (`{"success":true,"statusCode":200,"data":{"status":"ok","service":"HVAPI Backend"}}`)
- `GET https://careapi.vnvision.in/api/v1/pets` (unauthenticated) -> **HTTP 401**
- `DELETE https://careapi.vnvision.in/api/v1/pets/test` (unauthenticated) -> **HTTP 401**
- `GET https://careapi.vnvision.in/api/v1/pets/test/photo` (unauthenticated) -> **HTTP 401**

---

## 5. Database Preservation Checks (Non-Destructive)

Verified on production `careid` database before and after deployment (zero production pets deleted):
- `pets`: `16` total (`16` active `is_deleted = false`, `0` deleted `is_deleted = true`)
- `medical_records` (`pet_id IS NOT NULL`): `5` preserved
- `pet_clinical_records`: `1` preserved
- `pet_vaccinations`: `32` preserved

---

## 6. Automated Tests & Duplicate Prevention Verification

### Backend Jest (`D:\careid\backend`)
Command:
`npx jest src/modules/pet/tests/pet-delete-soft.spec.ts src/modules/pet/tests/pet-photo.service.spec.ts src/modules/pet/tests/pet.service.spec.ts src/modules/pet/tests/pet.repository.spec.ts`
- **Result:** **4 suites passed, 43/43 tests passed**
- Verified behaviors:
  - `PetRepository.deletePet` soft-deletes via `pet.updateMany` (`isDeleted: true`, `deletedAt`) and revokes `ACTIVE` `qrCode` rows without ever calling `pet.delete`.
  - Cross-account / non-owner deletion throws `ForbiddenException`; repeated deletion throws `NotFoundException`.
  - **Duplicate Prevention (`Meow` scenario):** Registering `Meow` -> linking clinical record -> soft-deleting `Meow` -> re-registering `Meow` produces a distinct pet ID, excludes the deleted `Meow` from both `PetService.getPets` and `PetRepository.findPetsForVeterinarian`, preserves the historical clinical record on the original pet ID, and blocks `updatePet` / `addClinicalRecord` on the deleted pet.
  - **Pet Photo Regression:** `PetPhotoService` excludes soft-deleted pets (`NotFoundException`) while preserving active pet photo behavior.

### Patient App Flutter (`D:\careid\CAREID_patient_app`)
Command:
`flutter test test/safe_delete_pet_test.dart test/pet_photo_record_count_duplicate_fix_test.dart`
- **Result:** **12/12 tests passed**

---

## 7. Physical Android Device Verification (`0025565BN000479`)

- Verified CareID Patient App (`com.example.care_id_doctor_app`, `versionCode=7`, `USE_LOCAL_BACKEND=false` targeting `https://careapi.vnvision.in/api/v1`) against the updated production backend without deleting any production pet:
  - Refreshed Pet Details (`Test 1`) and navigated back to **Pet Management**.
  - **Pet Management** loaded cleanly with `COMPANIONS ON FILE: 02` (`Test 1` and `Meow`).
  - Screenshot: `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\pet_mgmt_prod_list.png`

---

## 8. Remaining Risks / Notes

- **Legacy `hvapi_db` & Historical `_prisma_migrations`:** The VPS still contains the unused `hvapi_db` database and unrecorded historical migrations in `prisma/migrations` relative to `careid._prisma_migrations`. Future deployments should always pass `DATABASE_URL` from `.env` and avoid blind `prisma migrate deploy` without first baselining `_prisma_migrations` on `careid`.
- **No Production Pet Deleted:** Soft-delete behavior on live `DELETE /api/v1/pets/:id` was verified via unit/integration tests and schema/code deployment checks rather than deleting a real user pet in production.
