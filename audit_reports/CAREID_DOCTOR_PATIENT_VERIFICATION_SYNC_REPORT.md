# CareID — Doctor Verification Sync & Patient Auto-Verification Report

**Date:** 15 December 2026  
**Environment:** Local Docker Integration (`http://localhost:3001/api/v1`, Admin Web `http://localhost:5174`, PostgreSQL `careid_integration_db`)  
**Historical Bulk Reconciliation Executed?** **NO** (Dry-run completed; awaiting explicit approval of the eligible account list before updating any historical records)

---

## 1. Executive Summary

| Requirement | Implementation Status | Historical Data Modified? | Verification |
|---|---|---|---|
| **Part A — Existing Verified Doctors Reconciliation** | **DRY-RUN READY (awaiting approval)** | **NO (0 rows updated)** | 12 mismatches identified: **10 eligible** (full `verified_at` + `verified_by` audit evidence), **2 excluded** (missing audit metadata) |
| **Part A Step 3 — Future Doctor Approvals** | **IMPLEMENTED & DEPLOYED** | N/A (forward-only) | `doctor.service.ts:verifyDoctor()` idempotently syncs `users.accountVerificationStatus = 'VERIFIED'`; `doctor.service.spec.ts` **46/46 PASS** |
| **Part B — Patient Auto-Verification on Signup** | **ALREADY IMPLEMENTED & VERIFIED** | **NO (0 existing pending patients altered)** | `auth.service.ts:371–387` sets `accountVerificationStatus = 'VERIFIED'`, method `'OTP'`, and logs `PATIENT_ACCOUNT_VERIFIED_OTP`; `auth.service.spec.ts` **53/53 PASS** |

---

## 2. Part A — Historical Verified Doctors Dry-Run Analysis

Read-only query across `doctor_profiles` joined with `users` where `doctor_profiles.verification_status = 'VERIFIED'` and `COALESCE(users.account_verification_status, 'PENDING') <> 'VERIFIED'`.

- **Total Mismatches Found:** `12` (`6` Human Healthcare + `6` Veterinary Medicine)
- **Suspended / Blocked / Soft-Deleted Among These 12:** `0`

### A. Eligible for Controlled Reconciliation (`10` accounts — full admin approval audit evidence)

| Doctor Profile ID | User ID | Practice Type | `verified_at` | `verified_by` | User Status | Current `account_verification_status` |
|---|---|---|---|---|---|---|
| `034f0173-0787-47fd-862a-faec568ab2aa` | `3d2eee40-0f15-4c90-9295-25b772a2bfcb` | `HUMAN_HEALTHCARE` | `2026-11-24 04:32:24.316` | `bbd2fede-a078-4ff0-a7ee-e7a4ec044461` | `ACTIVE` | `PENDING` |
| `a1ebc2a8-882e-44d0-83ac-f7c1b0966fc8` | `1e901059-7844-45dc-8c34-715f2031ef31` | `HUMAN_HEALTHCARE` | `2026-11-24 10:00:34.441` | `bbd2fede-a078-4ff0-a7ee-e7a4ec044461` | `ACTIVE` | `PENDING` |
| `4e417b7a-448c-4993-88dc-2b8f96996a12` | `4c8b1b33-cd39-43d7-87da-3ce459f220b4` | `HUMAN_HEALTHCARE` | `2026-12-02 20:59:48.037` | `bbd2fede-a078-4ff0-a7ee-e7a4ec044461` | `ACTIVE` | `PENDING` |
| `c49545e2-d982-4c95-81a1-ab0360fbc263` | `7df47202-3d05-4f2b-8b58-15f84dc2aeb0` | `HUMAN_HEALTHCARE` | `2026-12-15 07:26:32.678` | `bbd2fede-a078-4ff0-a7ee-e7a4ec044461` | `ACTIVE` | `PENDING` |
| `ef13c89d-abd8-4d71-9042-b3b609267d9d` | `12fcede7-9f0c-45d3-bd30-26b9104df134` | `VETERINARY_MEDICINE` | `2026-11-24 07:51:50.804` | `bbd2fede-a078-4ff0-a7ee-e7a4ec044461` | `ACTIVE` | `PENDING` |
| `aeea06c8-7b45-4d75-8e75-a75b87ea397d` | `faaade8d-5378-4efc-9b80-e846406e2cac` | `VETERINARY_MEDICINE` | `2026-12-04 17:43:47.117` | `bbd2fede-a078-4ff0-a7ee-e7a4ec044461` | `ACTIVE` | `PENDING` |
| `4725e252-ff09-43ce-84dc-655cb05c872f` | `f8e84fde-aa58-4bb9-93ba-72409f6aef8d` | `VETERINARY_MEDICINE` | `2026-11-28 02:54:43.895` | `bbd2fede-a078-4ff0-a7ee-e7a4ec044461` | `ACTIVE` | `PENDING` |
| `030d1901-2dcd-4238-ac33-759802f3ca62` | `51c69043-c082-46e9-b9af-f74165634590` | `VETERINARY_MEDICINE` | `2026-12-04 17:38:24.502` | `bbd2fede-a078-4ff0-a7ee-e7a4ec044461` | `ACTIVE` | `PENDING` |
| `b1a671f4-70b9-49a7-853d-63677b6aa541` | `0065aead-e834-44f7-8916-974572e944c2` | `VETERINARY_MEDICINE` | `2026-12-08 19:17:36.719` | `bbd2fede-a078-4ff0-a7ee-e7a4ec044461` | `ACTIVE` | `PENDING` |
| `6482df32-a148-4da7-b455-0f7f51651280` | `423574ed-36ff-446a-81e6-c313e76452c8` | `VETERINARY_MEDICINE` | `2026-12-15 07:27:08.235` | `bbd2fede-a078-4ff0-a7ee-e7a4ec044461` | `ACTIVE` | `PENDING` |

### B. Excluded Pending Manual Review (`2` accounts — missing historical audit metadata)

| Doctor Profile ID | User ID | Practice Type | `verified_at` | `verified_by` | Reason Excluded |
|---|---|---|---|---|---|
| `771bee09-3092-4599-9e76-fc31f97f7d05` | `5cb9e3a5-6dab-4757-9143-524e317c1aaa` | `HUMAN_HEALTHCARE` | `NULL` | `NULL` | Missing original approval timestamp & admin actor (cannot sync without fabricating audit metadata) |
| `058e3aa8-c9bc-467a-ba11-9946938246a3` | `e392e66d-7e5a-43a8-9c38-a4ab39c8dbfa` | `HUMAN_HEALTHCARE` | `NULL` | `NULL` | Missing original approval timestamp & admin actor |

### C. Proposed Idempotent Reconciliation SQL (NOT EXECUTED — Approval Required)

```sql
BEGIN;

UPDATE users u
SET account_verification_status = 'VERIFIED',
    account_verified_at = dp.verified_at,
    account_verification_method = 'ADMIN',
    account_verified_by_id = dp.verified_by
FROM doctor_profiles dp
WHERE dp.user_id = u.id
  AND dp.deleted_at IS NULL
  AND dp.verification_status = 'VERIFIED'
  AND dp.verified_at IS NOT NULL
  AND dp.verified_by IS NOT NULL
  AND u.status = 'ACTIVE'
  AND COALESCE(u.account_verification_status::text, 'PENDING') <> 'VERIFIED';

COMMIT;
```

*Only the **10** eligible rows with real `verified_at` and `verified_by` will be updated once approved. The 2 accounts with `NULL` audit metadata remain untouched unless explicitly authorized.*

---

## 3. Part A Step 3 — Future Doctor Approvals (`verifyDoctor()`)

- **File:** `D:\careid\backend\src\modules\doctor\application\use-cases\doctor.service.ts` (lines 362–406)
- **Behavior Confirmed:**
  1. Updates `doctor_profiles.verificationStatus = 'VERIFIED'` with `verifiedBy`, `verifiedAt`, and `verificationNotes`.
  2. Assigns role `VETERINARIAN` (for vet practice) or `DOCTOR` (for human practice) — human and veterinary isolation preserved.
  3. Idempotently executes `prisma.user.updateMany` where `id: doctor.userId` and `accountVerificationStatus: { not: 'VERIFIED' }`, setting `accountVerificationStatus: 'VERIFIED'`, `accountVerifiedAt`, `accountVerificationMethod: 'ADMIN'`, and `accountVerifiedById`.
  4. Safe on repeated verification calls (does not overwrite earlier verification timestamp/method).

---

## 4. Part B — Patient Automatic Account Verification

- **File:** `D:\careid\backend\src\modules\auth\application\use-cases\auth.service.ts` (lines 371–387)
- **Status:** Already implemented, deployed in `careid-integration-backend`, and verified against PostgreSQL.
- **Behavior Confirmed:**
  - Runs **only after** successful OTP verification.
  - Runs **only when** `roles.includes('PATIENT')` and `accountVerificationStatus !== 'VERIFIED'`.
  - Sets `accountVerificationStatus = 'VERIFIED'` and `accountVerificationMethod = 'OTP'` (does **not** fabricate an admin approval).
  - Writes audit log event `PATIENT_ACCOUNT_VERIFIED_OTP`.
  - Does **not** modify `patient_profiles.status`, KYC, clinical consent, or doctor/vet/admin/staff accounts.
  - Does **not** retroactively alter existing pending patient accounts.

---

## 5. Automated Test & PostgreSQL Verification Results

| Check | Result |
|---|---|
| `jest doctor.service.spec.ts` | **PASS (46 / 46)** |
| `jest auth.service.spec.ts` | **PASS (53 / 53)** |
| `Admin_web` build (`npm run build`) | **PASS** (from prior step, no further UI changes needed) |
| PostgreSQL `users_total` | **`879`** |
| PostgreSQL `PENDING:NONE` | **`874`** |
| PostgreSQL `VERIFIED:ADMIN` | **`3`** |
| PostgreSQL `VERIFIED:OTP` | **`2`** (matches **`2`** `PATIENT_ACCOUNT_VERIFIED_OTP` audit log entries) |
| PostgreSQL `suspended_or_blocked_verified_docs` | **`0`** |

---

## 6. Files Changed in This Task

- No source files modified in this dry-run/audit step (both forward behaviors — `doctor.service.ts:verifyDoctor()` and `auth.service.ts:verifyOtp()` — were already implemented and deployed in the running integration backend).
- Report created: `D:\careid\audit_reports\CAREID_DOCTOR_PATIENT_VERIFICATION_SYNC_REPORT.md`

---

## 7. Remaining Blockers / Next Action

- **Awaiting Explicit User Approval:** Confirm whether to execute the transactional SQL above to reconcile the **10 eligible verified doctors** (4 Human + 6 Vet), and decide separately how to handle the **2 excluded demo/seed doctor profiles** (`771bee09-...`, `058e3aa8-...`) that lack `verified_at` / `verified_by`.
