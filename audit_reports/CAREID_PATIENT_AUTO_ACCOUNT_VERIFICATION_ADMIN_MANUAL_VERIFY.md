# CareID — Automatic Patient Account Verification & Manual Admin Verification Report

**Date:** 2026-12-14  
**Workspace:** `D:\careid`  
**Environment:** Local Docker integration stack (`careid-integration-backend`, `careid-integration-admin-web`, `careid-integration-postgres`)  
**Production modified:** No  
**Database reset / bulk-verification performed:** No  

## 1. Summary of Changes

### Database & Prisma Schema (`D:\careid\backend`)
- Added additive migration `prisma/migrations/20261214233000_user_account_verification/migration.sql` with:
  - `account_verification_status VARCHAR(20) NOT NULL DEFAULT 'PENDING'`
  - `account_verified_at TIMESTAMP(3)`
  - `account_verification_method VARCHAR(20)` (`'OTP'` | `'ADMIN'`)
  - `account_verified_by_id VARCHAR(255)`
- Updated `User` model in `prisma/schema.prisma` and regenerated Prisma Client (`v7.10.1`).
- Applied SQL to `careid_integration_db`: all **873 existing rows** defaulted to `PENDING` (zero bulk verification).
- Strictly separated account verification (`users.account_verification_status`) from:
  - `users.status` (active/inactive/blocked)
  - `patient_profiles.status` (onboarding profile completion: `DRAFT` | `COMPLETED`)
  - `doctor_profiles.verification_status` (clinical credential verification)
  - Identity/KYC/OCR document verification

### Backend Auto OTP Verification (`D:\careid\backend`)
- Added `markAccountVerified(userId, method, verifiedById?)` (idempotent `updateMany` where `accountVerificationStatus !== 'VERIFIED'`) to `IAuthRepository` / `AuthRepository`.
- Updated `AuthService.verifyOtp()` so that after OTP verification succeeds (and after the existing `ADMIN`/`SUPER_ADMIN` block check), `PATIENT` accounts are automatically marked `VERIFIED` with `method = 'OTP'`, timestamp `account_verified_at`, and audit log `PATIENT_ACCOUNT_VERIFIED_OTP`.
- Returned `accountVerificationStatus` inside the `verifyOtp()` response `user` payload.
- Does not alter `patient_profiles.status`, identity/KYC, or doctor/vet credentials.

### Backend Manual Admin Verification (`D:\careid\backend`)
- Exposed `accountVerificationStatus`, `accountVerifiedAt`, `accountVerificationMethod`, and `accountVerifiedById` on `ManagedUserEntity`, `ManagedUserResponseDto`, `AdminRepository.findUsers()`, `findUserById()`, `findPatients()`, and `findPatientById()`.
- Added `POST /api/v1/admin/users/:id/verify-account` on `AdminController` (protected by class-level `@Roles('ADMIN', 'SUPER_ADMIN')`).
- Implemented `AdminService.verifyUserAccount(id, adminUserId)` and `AdminRepository.verifyUserAccount(id, adminUserId)`:
  - Validates user exists (`404` otherwise).
  - Idempotently updates `accountVerificationStatus = 'VERIFIED'`, `accountVerifiedAt`, `accountVerificationMethod = 'ADMIN'`, and `accountVerifiedById = adminUserId`.
  - Writes audit log `ADMIN_USER_ACCOUNT_VERIFIED` on transition from non-verified to verified.

### Admin Web UI & Synchronization (`D:\careid\Admin_web`)
- Updated `src/services/userService.ts`:
  - Added `accountVerification*` fields to `BackendUser` and `UserItem`.
  - Mapped the User Directory verification badge strictly from authoritative `users.account_verification_status` (`VERIFIED` → `Verified`, else `Pending`), keeping `profileCompletion` separate.
  - Added `verifyUserAccount(id)` and `useVerifyUserAccountMutation()` (invalidates `USER_QUERY_KEYS.LIST`, `STATISTICS`, `DETAILS(id)`, and `['patients']`).
- Updated `src/services/patientService.ts`:
  - Mapped the Patients Directory verification badge strictly from authoritative `accountVerificationStatus` (`VERIFIED` → `Verified`, else `Pending`), keeping `profileStatus` separate.
- Updated `src/components/users/UserRowActionDropdown.tsx`:
  - Added `Verify Account` (enabled when `PENDING`) / `Verified` (disabled when `VERIFIED`) menu item.
- Updated `src/components/users/AdminUserDirectory.tsx`:
  - Wired `onVerifyAccount` to open a confirmation dialog (`Verify Account?`, `Cancel`, `Confirm Verification`), invoke `useVerifyUserAccountMutation()`, and display success/error feedback.
- Rebuilt and restarted `careid-integration-admin-web` (`index-8yVusXpr.js`).

## 2. Verification Matrix

| Check | Result | Evidence |
|---|---|---|
| Additive DB migration applied without bulk-verifying existing users | **PASS** | 4 columns added on `users`; 873 pre-existing rows remained `PENDING` |
| Prisma Client generation (`npx prisma generate`) | **PASS** | Generated Prisma Client v7.10.1 |
| Backend TypeScript build (`npm run build`) | **PASS** | `nest build` exited 0 |
| Admin Web Docker build (`tsc -b && vite build`) | **PASS** | Built `index-8yVusXpr.js` and restarted `careid-integration-admin-web` |
| `auth.service.spec.ts` Jest unit tests | **PASS** | Suite passed completely |
| `admin.service.spec.ts` Jest unit tests | **FAIL (pre-existing)** | 3 pre-existing mock failures in `createUser` (`findClinicalPracticeTypeByCode is not a function`), unrelated to this task |
| Live API: `GET /admin/users` exposes `accountVerificationStatus` | **PASS** | Returned `PENDING` on existing sample user |
| Live API: Invalid OTP does not verify patient account | **PASS** | `POST /auth/otp/verify` with `000000` returned HTTP `401` |
| Live API: Valid OTP (`123456`) auto-verifies synthetic patient account | **PASS** | HTTP `200`, `accountVerificationStatus=VERIFIED`, DB `method=OTP`, `has_at=true`, audit log `PATIENT_ACCOUNT_VERIFIED_OTP` count = 1 |
| Live API: Non-admin calling `POST /admin/users/:id/verify-account` rejected | **PASS** | HTTP `403` |
| Live API: Admin verifying missing user ID returns `404` | **PASS** | HTTP `404` |
| Live API: Admin manually verifies synthetic user | **PASS** | HTTP `200`, `accountVerificationStatus=VERIFIED`, DB `method=ADMIN`, `has_by_id=true`, `has_at=true`, audit log `ADMIN_USER_ACCOUNT_VERIFIED` count = 1 |
| PostgreSQL row distribution integrity | **PASS** | 873 `PENDING` (unchanged), 1 `VERIFIED/OTP` (synthetic), 1 `VERIFIED/ADMIN` (synthetic) |
| Authenticated browser visual check of `/admin/users` 3-dot menu & confirmation dialog | **NOT VERIFIED** | Requires interactive Admin Portal sign-in in browser |
| Physical Android Patient App signup E2E check | **NOT VERIFIED** | API OTP flow verified; device UI signup flow not re-run in this session |

## 3. Notes & Cleanup
- Two synthetic test users were created during live API verification (`+919999887766` for OTP auto-verification and `+919999887755` for manual Admin verification). They were left intact (non-destructive policy) and can be filtered/removed if desired.
- No credentials, tokens, or secrets were printed or committed.
