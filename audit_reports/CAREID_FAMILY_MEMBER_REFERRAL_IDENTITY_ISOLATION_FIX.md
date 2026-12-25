# CareID P0 — Family Member Referral Identity & Record Isolation Fix Report

**Date:** 2026-12-20  
**Priority:** P0 — Clinical Identity Isolation Bug Fix  
**Production Doctor Web:** `https://careiddoc.vnvision.in` (**DEPLOYED**)  
**Production Backend:** `https://careapi.vnvision.in/api/v1` (**DEPLOYED**)

---

## 1. Confirmed Root Cause

### Frontend (`D:\careid\doctor_web\src\pages\referrals\CreateReferralPage.tsx`)
Although `PatientProfilePage.tsx:561` already navigated using `appendSubjectQueryParams('/referrals/new', subjectQueryPayload)` (passing `patientId`, `bookingAccountId`, `familyMemberId`, `recipientType`, and `clinicalSubjectId`), `CreateReferralPage.tsx`:
1. **Ignored `familyMemberId`, `recipientType`, and `clinicalSubjectId`** — only read `searchParams.get('patientId')` (the main patient / booking account ID).
2. **Always fetched the main patient's profile and records** (`getPatientById(queryPatientId)` and `getPatientMedicalRecords(queryPatientId)`).
3. **Fabricated missing demographics** (`35 Yrs` for missing DOB, `'O Positive'` for missing blood group) instead of `'Not recorded'`.
4. **Omitted `recipientType` and `familyMemberId`** from the `POST /referrals` submission payload.

### Backend (`D:\careid\backend\src\modules\referral\`)
1. `ReferralService.createReferral()` already resolved and persisted `familyMemberId` via `resolveSubject(...)`.
2. **Authorization gap found:** `PrismaReferralRepository.validateMedicalRecordBelongsToPatient(medicalRecordId, patientProfileId)` checked **only** `rec.patientProfileId === patientProfileId` — it **never** checked `rec.familyMemberId`. A tampered request could attach a main patient's `SELF` record or family member B's record to family member A's referral. Furthermore, `referral.service.ts` called this validator *before* `resolveSubject(...)`.

---

## 2. Modified Files

### Doctor Web (Built & Deployed)
- `D:\careid\doctor_web\src\services\referralService.ts` — added optional `recipientType?: 'SELF' | 'FAMILY_MEMBER'` and `familyMemberId?: string` to `CreateReferralPayload`.
- `D:\careid\doctor_web\src\pages\referrals\CreateReferralPage.tsx`:
  - Resolves `FAMILY_MEMBER` vs `SELF` strictly from URL query parameters (`familyMemberId`, `recipientType`, `clinicalSubjectType`, `patientId`, `bookingAccountId`).
  - Clears previous subject state, records, and selected record IDs immediately on subject switch and guards async fetches with a generation ref (`latestSubjectLoadRef`) to prevent stale overwrites.
  - Fetches family member profile via `patientService.getDoctorPatientProfile('family:' + queryFamilyMemberId)` and records via `patientService.getPatientMedicalRecords(bookingId, { familyMemberId, recipientType: 'FAMILY_MEMBER' })`.
  - Applies defensive ownership filtering on loaded records (never falls back to main patient records).
  - Displays `'Not recorded'` for missing age, gender, or blood group (removed hardcoded `35` and `'O Positive'`).
  - Sends `patientId: activePatient.bookingAccountId`, `recipientType`, and `familyMemberId` (when `FAMILY_MEMBER`) on submission.
  - Updated `handleChangePatient()` to invalidate in-flight loads and clear all subject/record state cleanly.

### Backend (Implemented & Tested LOCALLY — NOT Deployed)
- `D:\careid\backend\src\modules\referral\domain\repositories\referral.repository.interface.ts` — added optional `familyMemberId?: string | null` parameter to `validateMedicalRecordBelongsToPatient`.
- `D:\careid\backend\src\modules\referral\infrastructure\database\referral.repository.ts` — validates `rec.familyMemberId` matches `familyMemberId` (or is null for `SELF`).
- `D:\careid\backend\src\modules\referral\application\use-cases\referral.service.ts` — moved `validateMedicalRecordBelongsToPatient` call after `resolveSubject(...)` and passes `resolvedSubject.familyMemberId`.
- `D:\careid\backend\src\modules\referral\tests\referral-record-isolation.spec.ts` — new unit tests covering Tests A, B, C, E, and cross-account isolation.

---

## 3. Build & Test Results

| Check | Result |
|---|---|
| Doctor Web `tsc -b && vite build` (`VITE_API_BASE_URL=https://careapi.vnvision.in`) | **PASS (0 errors)** (`dist/assets/index-BrUwl4Vq.js`) |
| Backend `npm run build` (`nest build`) | **PASS (0 errors)** |
| Backend `referral-record-isolation.spec.ts` (Tests A, B, C, E + cross-account) | **PASS (5/5)** |
| Backend `referral.service.spec.ts` (existing referral flows) | **PASS (36/36)** |
| **Backend Total** | **41/41 PASS (2/2 suites)** |

---

## 4. Deployment Status

- **Doctor Web Production (`https://careiddoc.vnvision.in`):** **DEPLOYED**
  - Backup: `/www/wwwroot/careid/backups/docweb_pre_referral_iso_20261220_162048.tar.gz`
  - Health check: `GET https://careiddoc.vnvision.in/` → **`200`**
- **Backend Production (`https://careapi.vnvision.in/api/v1`):** **DEPLOYED** (explicitly approved by user)
  - Backup directory: `/www/wwwroot/careid/backups/referral_iso_pre_20261220_163713` (`referral.repository.interface.ts`, `referral.repository.ts`, `referral.service.ts`, `pm2_meta.txt`)
  - Files deployed (only the 3 approved files, no `.env`, Prisma, or DB migration changes):
    - `src/modules/referral/domain/repositories/referral.repository.interface.ts`
    - `src/modules/referral/infrastructure/database/referral.repository.ts`
    - `src/modules/referral/application/use-cases/referral.service.ts`
  - Build & reload: `npm run build` (`nest build`, 0 errors) → `pm2 reload careid-backend --update-env`
  - PM2 status: `careid-backend` **`online`**, PID `359474` (restart count `16`)
  - Health checks:
    - `GET https://careapi.vnvision.in/api/v1/health` → **`200`** (`HVAPI Backend`, `status: ok`)
    - `POST https://careapi.vnvision.in/api/v1/referrals` (unauthenticated) → **`401`**
  - Rollback status: **Not needed** (deployment healthy; backup ready for restore if ever required).

---

## 5. Remaining Risks / Blockers

- **Authenticated browser walkthrough:** Live authenticated visual verification of the production family member referral flow was not captured autonomously during this run. Both Doctor Web and Backend production layers are now deployed and enforcing clinical subject & medical record isolation.
