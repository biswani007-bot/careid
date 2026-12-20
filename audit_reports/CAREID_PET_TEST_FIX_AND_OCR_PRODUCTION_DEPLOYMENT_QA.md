# CareID — PET Test Fix & OCR Classification Production Deployment QA Report

**Date:** 2026-12-19  
**Production VPS:** `161.97.89.183` (`/www/wwwroot/careid/backend`)  
**PM2 Process:** `careid-backend` (`pid 227520`, `online`)  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Database Migrations Run:** None  
**Status:** **FIXED, VERIFIED, DEPLOYED & HEALTHY**

---

## 1. PET Backend Test Failure Root Cause & Fix (Test-Only)

- **File:** `D:\careid\backend\src\modules\medical-record\tests\medical-record.service.spec.ts` (`M1 Category Preservation & Access Hardening` → `uploadRecordWithFile`)
- **Root Cause:** The test fixture's `PET` case omitted `petId`, did not stub `mockRepo.findPetById`, and its `mockRepo.createRecord` stub omitted `petId: data.petId ?? null` on the returned record. Production PET ownership validation (`medical-record.service.ts:582` and `871`) correctly rejected it.
- **Exact Test Changes (no production validation weakened):**
  1. Added `mockRepo.findPetById` returning an owned mock pet (`pet-owned-1`, `ownerUserId: mockUserId`).
  2. Added `petId: 'pet-owned-1'` to the `PET` test case and forwarded `petId` in `uploadRecordWithFile`.
  3. Persisted `petId: data.petId ?? null` in the test's `mockRepo.createRecord` stub.
- **Note:** This test-only change was **not** deployed to production.

---

## 2. OCR Classification Matrix Regression Tests (New)

- **File:** `D:\careid\backend\src\modules\ocr\tests\ocr-classification-matrix.spec.ts`
- Verified all 9 explicit combinations + `PET` preservation + idempotent update over conflicting OCR predictions:
  - `GENERAL_MEDICAL` + `Lab Report` → `LAB_REPORT`
  - `GENERAL_MEDICAL` + `Immunization` → `IMMUNIZATION`
  - `GENERAL_MEDICAL` + `Prescription` → `PRESCRIPTION`
  - `DENTAL` + `Lab Report` → `DENTAL_LAB_REPORT`
  - `DENTAL` + `Immunization` → `DENTAL_IMMUNIZATION`
  - `DENTAL` + `Prescription` → `DENTAL_PRESCRIPTION`
  - `VISION` + `Lab Report` → `VISION_LAB_REPORT`
  - `VISION` + `Immunization` → `VISION_IMMUNIZATION`
  - `VISION` + `Prescription` → `VISION_PRESCRIPTION`
  - `PET` + `Lab Report` → `PET`
  - Re-confirming an already-linked `medicalRecordId` updates the existing canonical record & encounter (`created: false`) without creating a duplicate.

---

## 3. Backend Test Results

- `npx jest --runInBand src/modules/medical-record/tests/medical-record.service.spec.ts`: **PASS (33/33 tests)**
- `npx jest --runInBand src/modules/ocr/tests/ocr-classification-matrix.spec.ts src/modules/ocr/tests/ocr.service.spec.ts`: **PASS (2/2 suites)**
- Combined: **3/3 targeted suites passed (51/51 tests passed)**.

---

## 4. Production Backups & Deployment

- **Fresh PostgreSQL 18 Backup:** `/root/careid_backups/careid_db_ocr_class_20261219_170240.sql.gz` (`5.5M`, `gzip -t` passed)
- **Previous Production File Backup (Rollback Ready):** `/root/careid_backups/ocr.repository.ts.20261219_170240.bak` (`66K`)
- **Single File Deployed:** `src/modules/ocr/infrastructure/database/ocr.repository.ts`
- **Build & Restart:** `npm run build` (`nest build`, 0 errors) → `pm2 restart careid-backend --update-env` (`pid 227520`, `online`)

---

## 5. Production Verification

- **PM2 Status:** `careid-backend` → `online` (`pid 227520`, `333.6mb`)
- **Health Check:** `GET https://careapi.vnvision.in/api/v1/health` → **HTTP 200**
- **Auth Rejection Checks (Non-Destructive):**
  - `GET /api/v1/records` (unauthenticated) → **HTTP 401**
  - `POST /api/v1/ocr/jobs/test/reevaluate-subject` (unauthenticated) → **HTTP 401**
  - `DELETE /api/v1/records/test` (unauthenticated) → **HTTP 401**
- **Clinical Record Counts (Unchanged Before & After):**
  - `total_records`: `257` → `257`
  - `family_records`: `43` → `43`
  - `soft_deleted_records`: `84` → `84`

---

## 6. Rollback Readiness

If a regression occurs:
1. `cp /root/careid_backups/ocr.repository.ts.20261219_170240.bak /www/wwwroot/careid/backend/src/modules/ocr/infrastructure/database/ocr.repository.ts`
2. `cd /www/wwwroot/careid/backend && npm run build && pm2 restart careid-backend --update-env`
3. Verify `GET https://careapi.vnvision.in/api/v1/health` returns `HTTP 200`.

Do not restore or reset the production database for code rollback.
