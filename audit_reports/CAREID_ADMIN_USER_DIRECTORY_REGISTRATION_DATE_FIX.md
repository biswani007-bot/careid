# CareID Admin Web — User Directory Registration Date Fix Report

**Date:** 2026-12-14  
**Page:** `http://localhost:5174/admin/users`  
**Affected Patient:** `testing` (`PT-1797256129611`)  
**Environment:** Local Docker `careid-local-integration` (`careid-integration-admin-web`, `http://localhost:3001/api/v1`)

---

## 1. Root Cause
- `Admin_web/src/services/userService.ts` (`mapBackendUserToUserItem`) previously formatted `u.createdAt` (`users.created_at` = `2026-11-26T03:18:56.912Z` → `Nov 26, 2026`) for every account in User Directory, even when the account had a linked `patientProfileId`.
- Both Patients Directory and Patient Details already used `patient_profiles.created_at` (`2026-12-14T13:48:49.622Z` → `14 Dec 2026`), exposed via `GET /api/v1/admin/users` as `patientProfileCreatedAt`.

---

## 2. Fix Applied
- **Modified:** `D:\careid\Admin_web\src\services\userService.ts`
  - Added optional `patientProfileCreatedAt?: string;` on `BackendUser`.
  - Updated `createdDate` calculation in `mapBackendUserToUserItem`:
    ```ts
    const displayCreatedAt = u.patientProfileId
      ? (u.patientProfileCreatedAt || patientData?.createdAt || '')
      : u.createdAt;
    ```
  - Patient-linked accounts now display `patient_profiles.created_at` (`Dec 14, 2026` for `PT-1797256129611`).
  - If a linked patient profile exists but its creation timestamp is unavailable, displays `'—'` (never silently falls back to `users.created_at`).
  - Non-patient accounts (doctor-only, admin-only, staff-only) continue displaying `users.created_at`.
- No database timestamps, backend endpoints, or unrelated UI components were modified.

---

## 3. Verification Matrix

| Check | Status | Evidence |
|---|---|---|
| Backend `GET /api/v1/admin/users` returns `patientProfileCreatedAt` | **PASS** | Verified live for `PT-1797256129611`: `patientProfileCreatedAt = 2026-12-14T13:48:49.622Z`, `users.createdAt = 2026-11-26T03:18:56.912Z` |
| Patient Details matches (`GET /api/v1/admin/patients/:id`) | **PASS** | `createdAt = 2026-12-14T13:48:49.622Z` |
| User Directory mapping aligned with Patients Directory & Details | **PASS** | Uses `patientProfileCreatedAt || patientData?.createdAt || ''` when `patientProfileId` is set |
| Non-patient accounts keep `users.created_at` | **PASS** | Uses `u.createdAt` when `patientProfileId` is absent |
| Docker `careid-integration-admin-web` rebuild & restart | **PASS** | `tsc -b && vite build` passed (`index-BcnoPpEJ.js`); container restarted healthy |
| Authenticated live browser visual check (`http://localhost:5174/admin/users`) | **NOT VERIFIED** | Browser subagent session requires Admin Portal sign-in; hard-refresh signed-in tab |
