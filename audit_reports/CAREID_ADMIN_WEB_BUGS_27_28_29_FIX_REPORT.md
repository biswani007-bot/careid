# CareID Admin Web — PDF Bugs #27, #28, and #29 Fix & Verification Report

**Date:** 2026-12-15  
**Environment:** Local Integration (`http://localhost:5174`, `http://localhost:3001/api/v1`, `careid-local-integration`)  
**Status:** **PASS** (All 3 bugs fixed, linted, built, deployed to `careid-integration-admin-web`, and verified in real browser across `1920x1080`, `1280x800`, and `393x852`)

---

## A. Executive Summary

| Bug # | Title | Status | Summary |
|---|---|---|---|
| **#27** | Session Duration Not Updating | **PASS** | Tracked `careid_session_started_at` on login/OTP verification in `AuthContext` + `authService`, preserved across navigation and browser refresh, cleared on logout/expiry, and calculated `HH:MM:SS` elapsed time from `Date.now() - sessionStartedAt`. |
| **#28** | Admin Header Identity Changes | **PASS** | Created `getAdminDisplayIdentity()` (`src/utils/adminIdentity.ts`), updated `AdminProfileAvatar`, `AdminHeader`, and all page-specific headers to read the authenticated `useAuth().user` identity and role instead of hardcoded names (`Dr. Evelyn Vance`, `Dr. Robert Chen`, `Dr. Evelyn Reed`, `Admin User`) or unrelated doctor photos. |
| **#29** | Incorrect Audit Log Date Placeholder | **PASS** | Removed hardcoded `'Oct 20, 2023 - Oct 27, 2023'` / `'2023-10-20'` / `'2023-10-27'` defaults in `AdminAuditLogExplorer.tsx`, added neutral `'Select date range'` placeholder, wired `startDate` and `endDate` to both `GET /api/v1/admin/audit-logs` and client filtering, and added `Clear` / `Reset` synchronization. |

---

## B. Original PDF References

Source: `D:\careid\CareID Patient App Bugs.pdf`, **CareID Admin Web — Bug List**, **Page 5**:
- **#27 — Session Duration Not Updating:** "My Profile shows Session Duration stuck at 00:00:00."
- **#28 — Admin Header Identity Changes:** "Header displays different user identities across pages, including Admin User, Dr. Evelyn Vance, Dr. Robert Chen, and Super Admin."
- **#29 — Incorrect Audit Log Date Placeholder:** "Audit Log Explorer displays an outdated date range: Oct 20, 2023 - Oct 27, 2023."

---

## C. Root Cause Analysis

1. **Bug #27:** `AdminProfileInformation.tsx` previously computed elapsed time from `activeSession?.createdAt` returned by `GET /api/v1/auth/sessions` (falling back to `Date.now()` on every mount). In the local integration environment, `activeSession.createdAt` was ~2 minutes ahead of the browser clock (`Date.now() - sessionStart < 0`), clamping `Math.max(0, ...)` to `0` (`00:00:00`), and `sessRes.data[0]` was not scoped to the current browser login session.
2. **Bug #28:** Multiple Admin Web pages implemented standalone headers instead of reading `useAuth()`. `AdminHeader.tsx` hardcoded `Admin User` / `Super Admin`; `AdminOcrPerformanceReport.tsx` and `AdminSystemHealthExport.tsx` hardcoded `Dr. Evelyn Vance (Super Admin)` with an Unsplash doctor photo; `AdminSystemSettingsAnnouncements.tsx` and `AdminSystemSettingsIntegrations.tsx` hardcoded `Dr. Robert Chen`; `AdminSystemSettingsRoles.tsx` hardcoded `Dr. Evelyn Reed`; `AdminSecurityCompliance.tsx` hardcoded `Super Administrator` / `CareID SecOps`; `AdminSystemSettingsGeneral.tsx` and `AdminSystemSettingsBranding.tsx` hardcoded `Admin User` and `doctorSarahJenkinsLarge`; `AdminProfileAvatar.tsx` hardcoded a static portrait image.
3. **Bug #29:** `AdminAuditLogExplorer.tsx` initialized `auditExplorerFilterSchema`, `defaultValues`, `appliedFilters`, `handleResetFilters()`, and `customStartDate`/`customEndDate` with `'Oct 20, 2023 - Oct 27, 2023'` / `'2023-10-20'` / `'2023-10-27'`, and neither `queryParams` nor `filteredRecords` passed or applied `startDate`/`endDate` to `useLiveAuditLogsQuery`.

---

## D. Files Modified

- `D:\careid\Admin_web\src\utils\adminIdentity.ts` (new helper: `getAdminRoleLabel`, `getAdminInitials`, `getAdminDisplayIdentity`)
- `D:\careid\Admin_web\src\services\apiClient.ts` (`TOKEN_STORAGE_KEYS.SESSION_STARTED_AT`, cleared in `clearStoredAuthTokens`)
- `D:\careid\Admin_web\src\services\authService.ts` (`UserSession` optional `fullName`/`avatarUrl`, `getStoredSessionStartedAt`, `storeSessionStartedAt` set on login/OTP verify and preserved on `verifyActiveSession`)
- `D:\careid\Admin_web\src\context\AuthContext.tsx` (exposed `sessionStartedAt` in `AuthContextType`, synchronized on login, OTP verify, `refreshSession`, and `logout`)
- `D:\careid\Admin_web\src\components\common\AdminProfileAvatar.tsx` (renders authenticated user avatar URL when present or deterministic initials badge from `useAuth()`)
- `D:\careid\Admin_web\src\components\common\AdminHeader.tsx` (uses `useAuth()` + `getAdminDisplayIdentity`)
- `D:\careid\Admin_web\src\components\profile\AdminProfileInformation.tsx` (uses `sessionStartedAt` elapsed timer, `getAdminDisplayIdentity`, and `<AdminProfileAvatar />` hero fallback)
- `D:\careid\Admin_web\src\components\dashboard\AdminDashboard.tsx` (uses `<AdminProfileAvatar />` and `identity.fullTitle`)
- `D:\careid\Admin_web\src\components\facilities\AdminAddFacility.tsx` (replaced hardcoded `Admin User` / `Super Admin`)
- `D:\careid\Admin_web\src\components\facilities\AdminEditFacility.tsx` (replaced hardcoded `SA` / `Admin User` / `Super Admin`)
- `D:\careid\Admin_web\src\components\facilities\AdminFacilityDetails.tsx` (replaced hardcoded `Admin User` / `Super Admin`)
- `D:\careid\Admin_web\src\components\facilities\AdminStaffMapping.tsx` (replaced hardcoded `Admin User` / `Super Admin`)
- `D:\careid\Admin_web\src\components\reports\AdminOcrPerformanceReport.tsx` (replaced `Dr. Evelyn Vance` + Unsplash photo)
- `D:\careid\Admin_web\src\components\reports\AdminSystemHealthExport.tsx` (replaced `Dr. Evelyn Vance` + Unsplash photo)
- `D:\careid\Admin_web\src\components\security\AdminSecurityCompliance.tsx` (replaced `Super Administrator` / `CareID SecOps`)
- `D:\careid\Admin_web\src\components\settings\AdminSystemSettingsAnnouncements.tsx` (replaced `Dr. Robert Chen` + `doctorSarahJenkinsLarge`)
- `D:\careid\Admin_web\src\components\settings\AdminSystemSettingsIntegrations.tsx` (replaced `Dr. Robert Chen`)
- `D:\careid\Admin_web\src\components\settings\AdminSystemSettingsRoles.tsx` (replaced `Dr. Evelyn Reed`)
- `D:\careid\Admin_web\src\components\settings\AdminSystemSettingsGeneral.tsx` (replaced `Admin User` + `doctorSarahJenkinsLarge`)
- `D:\careid\Admin_web\src\components\settings\AdminSystemSettingsBranding.tsx` (replaced `Admin User` / `Enterprise SysAdmin` + `doctorSarahJenkinsLarge`)
- `D:\careid\Admin_web\src\components\audit\AdminAuditLogExplorer.tsx` (removed 2023 placeholders, added `Select date range` default, `Clear` button, `startDate`/`endDate` API query & local filtering)

---

## E. Implementation Details

- **Session Duration (#27):** `SESSION_STARTED_AT` is written once upon successful `loginWithBackend` or `verifyOtp` using `Date.now()` in the active storage (`localStorage` or `sessionStorage`). `verifyActiveSession` preserves an existing `SESSION_STARTED_AT` across token refreshes and page reloads, and `clearStoredAuthTokens` removes it on logout or invalid/expired sessions. `AdminProfileInformation` computes `Math.max(0, Math.floor((Date.now() - sessionStartedAt) / 1000))` on mount and every `1000ms` while authenticated.
- **Header Identity (#28):** `getAdminDisplayIdentity(user)` resolves `displayName` from `user.fullName || user.email || user.phone || 'Administrator'`, maps `user.roles` (`SUPER_ADMIN` -> `Super Admin`, `FACILITY_ADMIN` -> `Facility Admin`, `ADMIN` -> `Admin`), and derives deterministic initials (`SU` for `superadmin@careid.test`).
- **Audit Log Date Filter (#29):** `dateRange` defaults to `''` (`Select date range`). Applying a range formats the label (e.g., `Dec 01, 2026 - Dec 15, 2026`) and passes `startDate` and `endDate` (`YYYY-MM-DD`) to `useLiveAuditLogsQuery` (`GET /api/v1/admin/audit-logs?page=1&limit=10&startDate=2026-12-01&endDate=2026-12-15`). Clicking `Clear` or `Reset` clears `startDate`/`endDate` and restores `Select date range`.

---

## F. Before / After Behavior

| Bug | Before | After |
|---|---|---|
| **#27** | `Session Duration` stuck at `00:00:00` on My Profile. | Starts at `00:00:00` on login, increments live (`00:00:15` -> `00:00:19`), persists across navigation and page reload (`00:06:39` -> `00:06:43`), and resets cleanly on logout/re-login. |
| **#28** | Headers showed `Admin User`, `Dr. Evelyn Vance`, `Dr. Robert Chen`, `Dr. Evelyn Reed`, `CareID SecOps`, `Enterprise SysAdmin`, and unrelated doctor photos. | All 19+ checked routes consistently display the authenticated user (`superadmin@careid.test`, `Super Admin`, `SU` initials) across navigation and reload. |
| **#29** | Audit Log Explorer displayed `Oct 20, 2023 - Oct 27, 2023` disconnected from API queries. | Displays `Select date range` when unfiltered, updates to `Dec 01, 2026 - Dec 15, 2026` when applied with matching `startDate`/`endDate` API query params, and clears/resets cleanly. |

---

## G. Verification Results

- **Lint (`npm run lint` / `oxlint`):** **0 errors** (410 pre-existing warnings across 808 files).
- **TypeScript & Vite Build (`npm run build`):** **0 errors**, built `dist/` cleanly in 3.15s.
- **Docker Rebuild:** `docker compose -f D:\careid\docker-compose.integration.yml up -d --build --no-deps admin-web` succeeded cleanly; PostgreSQL, backend, and OTP `123456` untouched.
- **Browser & API Verification (`http://localhost:5174`):**
  - Bug #27: Verified live tick (`00:00:00` -> `00:00:15`), navigation continuity (`00:00:19`), logout/re-login reset (`00:00:00` -> `00:00:05`), reload continuity (`00:00:06` -> `00:00:09` and `00:06:39` -> `00:06:43`), and clean `SU` hero avatar.
  - Bug #28: Verified consistent `SU` / `superadmin@careid.test` / `Super Admin` identity across 19 routes and after browser reload; zero hardcoded placeholder names found.
  - Bug #29: Verified absence of `Oct 20, 2023 - Oct 27, 2023`, `Select date range` placeholder, `GET /api/v1/admin/audit-logs?page=1&limit=10&startDate=2026-12-01&endDate=2026-12-15` (HTTP 200), `Clear` & `Reset` behavior, and reload persistence.
  - Regression (#24–#26): Verified single dropdown arrows, route-specific `document.title`, and `CareID > Settings > Admin Profile` breadcrumb across `1920x1080`, `1280x800`, and `393x852`.
  - Console & Network: **0 console errors** and **0 HTTP 4xx/5xx API failures**.

---

## H. Remaining Limitations

- **Pre-existing `393x852` mobile header/table layout issues (unrelated to Bugs #27–#29):** At `393x852`, `/admin/settings/announcements`, `/admin/profile`, and `/admin/audit-log-explorer` exhibit pre-existing top-bar/tab-bar/pagination horizontal clipping on narrow mobile viewports. Left untouched to strictly preserve scope for Bugs #27–#29.
- **Single-account verification:** Verified with `superadmin@careid.test` (`SUPER_ADMIN`); `ADMIN` and `FACILITY_ADMIN` role label mappings were verified via code inspection (`src/utils/adminIdentity.ts`).
