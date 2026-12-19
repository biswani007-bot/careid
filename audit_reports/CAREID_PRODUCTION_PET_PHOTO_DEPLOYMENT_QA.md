# CareID — Production Pet Photo Deployment QA Report

**Date:** 2026-12-19  
**Target VPS:** `161.97.89.183` (`vmi2673411`)  
**Backend Directory:** `/www/wwwroot/careid/backend`  
**PM2 Process:** `careid-backend`  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Android Device:** `0025565BN000479` (`com.example.care_id_doctor_app`, `versionCode=6`)

---

## 1. Production Preflight Findings

- `careid-backend` (PM2 id `2`) was `online` in `fork_mode` (Node `22.18.0`, `/www/wwwroot/careid/backend/dist/src/main.js`).
- `public.pets` in PostgreSQL 18.0 contained `16` existing rows and lacked `photo_key`.
- `/www/wwwroot/careid/backend` is a non-git release directory; `pet-photo.service.ts` and `Pet.photoKey` were absent prior to deployment.
- `data/uploads` was present alongside `data/uploads/family-photos`.

---

## 2. Backup Verification

- **PostgreSQL 18.0 Dump (`/www/server/pgsql/bin/pg_dump`):**  
  `/root/careid_backups/careid_db_20261219_094034.sql.gz` (`5.4M`, `gzip -t` verified).
- **Backend Release Archive (preserving `node_modules` and `data/uploads`):**  
  `/root/careid_backups/careid_backend_20261219_092754.tar.gz` (`13M`).

---

## 3. Migration & Deployment Status

- **User Approval:** Explicitly approved before migration and deployment.
- **Additive Migration Applied (`20261219093000_add_pet_photo_key`):**
  ```sql
  ALTER TABLE "pets" ADD COLUMN IF NOT EXISTS "photo_key" TEXT;
  ```
  Executed via `psql "$DATABASE_URL"` (`ALTER TABLE`) and recorded via `npx prisma migrate resolve --applied 20261219093000_add_pet_photo_key`.
- **Existing Pets Preserved:** `SELECT COUNT(*) AS pet_count, COUNT(photo_key) AS pets_with_photo FROM pets;` -> `16` pets preserved, `0` with `photo_key`.
- **Deployed Approved Files Only:**
  - `prisma/schema.prisma` (`Pet.photoKey`) + `prisma/migrations/20261219093000_add_pet_photo_key/migration.sql`
  - `src/modules/pet/domain/entities/pet.entity.ts`
  - `src/modules/pet/infrastructure/database/pet.repository.ts`
  - `src/modules/pet/application/use-cases/pet-photo.service.ts`
  - `src/modules/pet/presentation/controllers/pet.controller.ts`
  - `src/modules/pet/pet.module.ts`
- **Build & Restart:** `npx prisma generate` -> `npm run build` (`nest build`) -> `pm2 restart careid-backend` -> `online` (`pid 189096`, `mem 116.2mb`).
- **Startup Log:** `Nest application successfully started` / `CareID API is running on http://127.0.0.1:7986/api/v1 (production)`.

---

## 4. API & Authorization Verification

- `GET https://careapi.vnvision.in/api/v1/health` -> `HTTP 200`
- `GET https://careapi.vnvision.in/api/v1/pets/test-id/photo` (unauthenticated) -> `HTTP 401`
- `PUT https://careapi.vnvision.in/api/v1/pets/test-id/photo` (unauthenticated) -> `HTTP 401`
- `DELETE https://careapi.vnvision.in/api/v1/pets/test-id/photo` (unauthenticated) -> `HTTP 401`
- Backend unit suite (`pet-photo.service.spec.ts`, `pet.service.spec.ts`, `pet.repository.spec.ts`): **38/38 passed** (ownership `ForbiddenException`, 5 MiB limit `PayloadTooLargeException`, malformed image `BadRequestException`, missing pet `NotFoundException`).

---

## 5. Patient App Verification (`0025565BN000479`)

- Verified Pet Management (`pet_mgmt_prod_verify.png`) and Pet Details (`pet_details_prod_verify.png`) against the updated production backend (`https://careapi.vnvision.in/api/v1`).
- Existing pets with `photoKey = null` (e.g., `Test 1`, `Roxy`) continue rendering cleanly with the default paw icon fallback.
- **Screenshots:**
  - `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\pet_mgmt_prod_verify.png`
  - `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\pet_details_prod_verify.png`

---

## 6. Rollback Readiness & Remaining Notes

- **Rollback Readiness:** Both `/root/careid_backups/careid_backend_20261219_092754.tar.gz` (`13M`) and `/root/careid_backups/careid_db_20261219_094034.sql.gz` (`5.4M`) remain intact on the VPS.
- **Note on Live Photo Upload E2E:** No new test pet or photo was created/uploaded in production on the user's live account during post-deploy smoke verification to avoid modifying production data; authenticated upload/retrieval/isolation behavior is verified by the backend `PetPhotoService` unit suite (`38/38`) and Patient App widget/multipart tests (`14/14`).
