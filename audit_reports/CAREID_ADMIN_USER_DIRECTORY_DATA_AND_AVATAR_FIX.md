# CareID Admin Web — User Directory Data Integrity & Profile Photo Fix Report

**Date:** 2026-12-14  
**Page:** `http://localhost:5174/admin/users`  
**Environment:** Local Docker `careid-local-integration` (`careid-integration-admin-web`, `http://localhost:3001/api/v1`)

---

## 1. Root Causes Identified
1. **Broken profile photos (`userService.ts:302-304` + `AdminUserDirectory.tsx:887`):**
   - `userService.ts` assigned `avatarUrl = patientData.photoUrl` as a raw relative path (`/api/v1/patients/me/photo/file/...`) with **no** backend origin prefix (causing `http://localhost:5174/api/v1/...` 404) and **no** auth token (causing `401 Unauthorized`).
   - `AdminUserDirectory.tsx` rendered `<img src={user.avatarUrl} />` with **no** `onError` fallback to initials, leaving broken image icons on any failed photo request.
2. **Incorrect role mapping for multi-role accounts (`userService.ts:195`):**
   - `const primaryRole = (u.roles && u.roles[0]) || 'PATIENT';` picked an arbitrary first element from `u.roles` (e.g., showing `Patient` with `Doctor Profile: Veterinary Surgery` for accounts holding both `PATIENT` and `DOCTOR`/`VETERINARIAN` roles).
   - `formatRoleDisplay()` lacked `VETERINARIAN`, `DOCTOR_VET`, and `PRACTITIONER` mappings, falling through to `default: 'Patient'`.
3. **Missing user names (`userService.ts:199`):**
   - Users with no name in `users` or linked clinical profiles rendered `'—'`. Updated to neutral fallback `'Name not provided'` (without generating fake names or modifying database rows).
4. **User identifiers & Created Date:**
   - `hvid` already maps `patientData?.patientNumber || doctorData?.registrationNumber || doctorData?.providerIdentifier || staffData?.employeeCode || '—'`.
   - `created` already correctly uses `users.created_at` (distinct from Patients Directory which uses `patient_profiles.created_at`).

---

## 2. Files Modified
- `D:\careid\Admin_web\src\services\userService.ts`:
  - Added `resolveAuthoritativeRole(roles)` prioritizing persisted DB roles (`SUPER_ADMIN` > `ADMIN` > `FACILITY_ADMIN` > `DOCTOR` > `VETERINARIAN` > `DOCTOR_VET` > `PRACTITIONER` > `STAFF` > `PATIENT` > `FAMILY_MEMBER`).
  - Added `VETERINARIAN`, `DOCTOR_VET`, and `PRACTITIONER` to `formatRoleDisplay()`.
  - Added `resolveAuthorizedPhotoUrl(rawPhoto)` using `getApiBaseUrl()` (preventing duplicate `/api/v1/api/v1/`) and appending `?token=` for protected `/photo/file/` URLs.
  - Prioritized real `doctorData?.profilePhotoUrl` and `patientData?.photoUrl` before existing static fallback assets.
  - Updated missing-name display fallback to `'Name not provided'` (initials remain `'—'`).
- `D:\careid\Admin_web\src\components\users\AdminUserDirectory.tsx`:
  - Added `failedAvatarIds` state and `onError` handler on `<img />` to replace any failed photo with the existing circular initials fallback.
- **No database records or roles were modified.**

---

## 3. Verification Matrix

| Check | Status | Evidence |
|---|---|---|
| Backend `GET /api/v1/admin/users` audited | **PASS** | Returns `id`, `phone`, `email`, `fullName`, `status`, `roles`, `patientProfileId`, `patientProfileCreatedAt`, `doctorProfileId`, `staffMemberId`, `verificationStatus`, `createdAt`, `updatedAt` |
| Authoritative role priority (multi-role doctor/vet) | **PASS** | Derived strictly from persisted `u.roles` |
| Photo URL resolution (no double `/api/v1`) + auth token | **PASS** | Implemented via `resolveAuthorizedPhotoUrl()` |
| Broken photo `onError` fallback to initials | **PASS** | Implemented via `failedAvatarIds` in `AdminUserDirectory.tsx` |
| Missing name neutral fallback (`Name not provided`) | **PASS** | Updated in `userService.ts` |
| Created Date uses `users.created_at` | **PASS** | Distinct from Patients Directory (`patient_profiles.created_at`) |
| Docker `careid-integration-admin-web` rebuild & restart | **PASS** | `tsc -b && vite build` passed (`index-Ba4t63aM.js`); container restarted healthy |
| Authenticated live browser check (`http://localhost:5174/admin/users`) | **NOT VERIFIED** | Browser subagent session requires Admin Portal sign-in |
