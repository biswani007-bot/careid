# CareID Admin Web — User Directory Date Sorting & Verification Status Fix Report

**Date:** 2026-12-14  
**Page:** `http://localhost:5174/admin/users`  
**Affected Patient:** `testing` (`PT-1797256129611`)  
**Environment:** Local Docker `careid-local-integration` (`careid-integration-admin-web`, `http://localhost:3001/api/v1`)

---

## 1. Root Causes Identified

### Issue 1 — Date Sorting Order
- `Admin_web/src/services/userService.ts` (`fetchUsers`) did not sort `mappedUsers` by the effective `Created` timestamp before paginating (`slice(startIndex, startIndex + limit)`).
- Order came straight from `GET /api/v1/admin/users` (sorted by `users.created_at`), which placed `PT-1797256129611` (`users.created_at = 2026-11-26`, `patient_profiles.created_at = 2026-12-14`) out of order relative to its displayed `Dec 14, 2026` registration date.

### Issue 2 — Verification Status Inconsistency (`PT-1797256129611`)
Verified directly in PostgreSQL (`careid_integration_db`):
| Column | Stored Value |
|---|---|
| `patient_profiles.status` | **`DRAFT`** |
| `users.status` | **`ACTIVE`** |
| `patient_profiles.created_at` | `2026-12-14 13:48:49.622` |
| `users.created_at` | `2026-11-26 03:18:56.912` |

- **User Directory (`userService.ts:297`)** correctly checked `patientData.profileStatus === 'COMPLETED'` → **`Pending`**.
- **Patients Directory (`patientService.ts:265-269`)** had a false-positive condition `raw.patientProfileId || ...`, which marked **every** patient with a profile ID as **`Verified`** even when `profile_status` was **`DRAFT`**.

---

## 2. Fixes Applied
- **`D:\careid\Admin_web\src\services\userService.ts`:**
  - Stored `patientProfileCreatedAt: u.patientProfileCreatedAt || patientData?.createdAt || undefined` on mapped `UserItem`.
  - Sorted `mappedUsers` **before pagination** (after filter chips and search) descending by effective timestamp (`u.patientProfileId ? u.patientProfileCreatedAt : u.createdAt`), treating missing/invalid timestamps as oldest (`Number.NEGATIVE_INFINITY`) with deterministic secondary tie-breaker `b.id.localeCompare(a.id)`.
- **`D:\careid\Admin_web\src\services\patientService.ts`:**
  - Removed the false-positive `raw.patientProfileId ||` check from `isVerified`. Both **Patients Directory** and **User Directory** now require persisted `profileStatus === 'COMPLETED'` to display `Verified`, and otherwise display **`Pending`**.
- **No database records, verification states, or timestamps were modified.**

---

## 3. Verification Matrix

| Check | Status | Evidence |
|---|---|---|
| PostgreSQL verification state audited (`PT-1797256129611`) | **PASS** | `patient_profiles.status = DRAFT`, `users.status = ACTIVE` |
| Sorting uses effective timestamp (Newest → Oldest) before pagination | **PASS** | Implemented in `fetchUsers` right before `slice(startIndex, startIndex + limit)` |
| Missing/invalid timestamps sorted last with deterministic tie-breaker | **PASS** | `Number.NEGATIVE_INFINITY` + `b.id.localeCompare(a.id)` |
| Search & filters preserve descending order | **PASS** | Sort runs after chips & search filters |
| Verification consistency (User Directory ↔ Patients Directory) | **PASS** | Both strictly require `profileStatus === 'COMPLETED'` |
| Docker `careid-integration-admin-web` rebuild & restart | **PASS** | `tsc -b && vite build` passed (`index-uJL1MvRx.js`); container restarted healthy |
| Authenticated live browser visual check (`http://localhost:5174/admin/users`) | **NOT VERIFIED** | Browser subagent session requires Admin Portal sign-in; hard-refresh signed-in tab |
