# CareID Admin Web — PDF Bugs #34–#39 Fix & Verification Report

**Date:** 2026-12-15  
**Environment:** Local Integration (`http://localhost:5174`, `http://localhost:3001/api/v1`, `careid_integration_db`, `careid-local-integration`)

---

## Required Status Table

| Bug | Description | Final Status |
|---|---|---|
| #34 | Legal Sidebar Highlight | **PASS** |
| #35 | Settings Announcements Layout | **PASS** |
| #36 | Synthetic Test Probe Records | **NEEDS APPROVAL** |
| #37 | High Priority Tasks Table | **PASS** |
| #38 | Pet Vault Search | **PASS** |
| #39 | Login Title and Authentication | **ALREADY FIXED** |

---

## 1. Executive Summary

- **#34 (Legal Sidebar Highlight):** Fixed `AdminSidebar.tsx`, `AdminPrivacyPolicyPage.tsx`, and `AdminTermsConditionsPage.tsx` so Legal pages no longer highlight `CMS Content`. Verified across direct navigation, refresh, and Back/Forward navigation.
- **#35 (Settings Announcements Layout):** Fixed `.announcements-subnav-tabs` and `.announcements-subnav-tab` in `AdminSystemSettingsAnnouncements.css` so all 7 settings tabs wrap cleanly without clipping or horizontal overflow across `1920x1080`, `1280x800`, and `393x852`.
- **#36 (Synthetic Test Probe Records):** Read-only PostgreSQL inspection confirmed `PROBE_409_89782` and `PROBE_FK_1795541237103` exist in `clinical_practice_types` (`is_deleted = false`) and are referenced by 2 `doctor_profiles` rows. Per strict data-safety rules, no records were deleted, modified, or hidden; explicit approval is requested before cleanup.
- **#37 (High Priority Tasks Table):** Fixed `.tasks-table` padding/wrapping and mobile `.dashboard-grid-container` stacking (`1fr` below 640px) in `AdminDashboard.css` so all 5 columns and action buttons render cleanly without clipping at `1920x1080`, `1280x800`, and `393x852`.
- **#38 (Pet Vault Search):** Added 300ms debounced search-as-you-type with a monotonic `petSearchSeqRef` stale-response guard in `AdminPetDirectory.tsx`, preserving Enter submission, species filter, and empty states.
- **#39 (Login Title and Authentication):** Verified unauthenticated title (`CareID Admin Portal — Secure Login`), empty credentials, 0 pre-login 401/403 requests, protected route redirect, post-login title updates, and logout title restoration.

---

## 2. Original PDF References

Source: `D:\careid\CareID Patient App Bugs.pdf`, **CareID Admin Web — Bug List**, **Page 5**:
- **#34 — Legal Sidebar Highlight Incorrect:** "Legal pages incorrectly highlight CMS Content in the sidebar."
- **#35 — Settings Announcements Layout Issue:** "The tab bar is clipped on the Announcements page."
- **#36 — Test Probe Records Visible:** "Clinical Practice Types settings display old synthetic test entries such as PROBE_409_*."
- **#37 — Dashboard High Priority Tasks Table Clipped:** "Some table content is not fully visible."
- **#38 — Pet Vault Search Issue:** "Search does not automatically filter results until Enter is pressed."
- **#39 — Login Page Title and Authentication State:** "The login page makes API requests before authentication and retains an incorrect page title after login."

---

## 3. Baseline Reproduction Results

- **#34:** Reproduced — `AdminPrivacyPolicyPage` and `AdminTermsConditionsPage` highlighted `CMS Content`.
- **#35:** Reproduced — Announcements settings tab bar clipped rightmost tabs without wrapping.
- **#36:** Reproduced (read-only) — `PROBE_409_89782` and `PROBE_FK_1795541237103` displayed on `/admin/settings/clinical-practice-types`.
- **#37:** Reproduced — High Priority Tasks table clipped the 5th column (`Action`) at `1280x800` and collapsed to `40px` width at `393x852`.
- **#38:** Reproduced — typing in Pet Vault search did not call `GET /api/v1/pets?search=...` until Enter was pressed.
- **#39:** Already fixed — unauthenticated `/` showed empty inputs, `"CareID Admin Portal — Secure Login"`, and 0 401/403 API calls.

---

## 4. Root Cause of Each Bug

- **#34:** `AdminPrivacyPolicyPage.tsx:173` and `AdminTermsConditionsPage.tsx:174` passed `activeNav="cms"`, and `AdminSidebar.tsx:75` explicitly matched `p.startsWith('/admin/legal')` inside the `cms` branch of `resolveActiveSidebarLeaf()`.
- **#35:** `.announcements-subnav-tabs` had `min-width: max-content;` inside `.announcements-subnav-bar` (`scrollbar-width: none; overflow-x: auto;`), causing rightmost tabs to clip invisibly on narrower viewports.
- **#36:** Two historical synthetic `clinical_practice_types` rows (`PROBE_409_89782`, `PROBE_FK_1795541237103`) remain `ACTIVE` with `is_deleted = false` in `careid_integration_db`, and `doctor_profiles` references them (`doctor_refs = 2`).
- **#37:** `.tasks-table` forced `min-width: 540px;` with `18px` horizontal cell padding and `white-space: nowrap`, overflowing the ~510px left grid column at `1280x800`; at `393x852`, `.dashboard-grid-container` kept `grid-template-columns: minmax(0, 1.8fr) minmax(280px, 340px)`, squeezing `.priority-tasks-card` to `40px`.
- **#38:** `AdminPetDirectory.tsx`'s `useEffect` depended only on `[speciesFilter]` and omitted `search`, so `loadPets()` only ran on species filter change or form `onSubmit` (Enter).
- **#39:** Previously resolved by empty `defaultValues` in `AdminLogin.tsx`, token-gated `BrandingContext`, and `RouteTitleUpdater` in `App.tsx`.

---

## 5. Files Modified

- `D:\careid\Admin_web\src\components\common\AdminSidebar.tsx`
- `D:\careid\Admin_web\src\components\legal\AdminPrivacyPolicyPage.tsx`
- `D:\careid\Admin_web\src\components\legal\AdminTermsConditionsPage.tsx`
- `D:\careid\Admin_web\src\components\settings\AdminSystemSettingsAnnouncements.css`
- `D:\careid\Admin_web\src\components\dashboard\AdminDashboard.css`
- `D:\careid\Admin_web\src\components\pets\AdminPetDirectory.tsx`

---

## 6. Exact Fixes Implemented

- **#34:** Removed `|| p.startsWith('/admin/legal')` from the `cms` branch in `AdminSidebar.tsx`, added explicit `return ''` for `/admin/legal` and legal alias routes in `resolveActiveSidebarLeaf`, and changed `activeNav="cms"` to `activeNav=""` in `AdminPrivacyPolicyPage.tsx` and `AdminTermsConditionsPage.tsx`.
- **#35:** Updated `.announcements-subnav-bar` (`overflow-x: visible;`), `.announcements-subnav-tabs` (`flex-wrap: wrap;`), and `.announcements-subnav-tab` (`flex: 0 1 auto; padding: 10px 12px 12px 12px;`) in `AdminSystemSettingsAnnouncements.css`.
- **#37:** Updated `AdminDashboard.css`: `.tasks-table` (`min-width: 0;`), `.tasks-table th/td` (`padding: 11px 10px` / `12px 10px`), `.task-entity-text` (`max-width: 165px; overflow-wrap: anywhere;`), and added `.dashboard-grid-container { grid-template-columns: 1fr; }` inside `@media (max-width: 639px)`.
- **#38:** Added `petSearchSeqRef` (stale-response guard) and a `300ms` debounced `useEffect` on `[search]` in `AdminPetDirectory.tsx`, preserving `handleSearchSubmit` on Enter.

---

## 7. Additional Bugs Discovered and Fixed

- **Discovered & Fixed during verification (#37 mobile grid collapse):** At `393x852`, `.dashboard-grid-container` did not stack to `1fr`, collapsing `.priority-tasks-card` to `40px` wide and causing `Quick Actions`/`System Logs` overlap. Fixed in `AdminDashboard.css` (`@media (max-width: 639px)`).
- **Observational note (#35 sibling page):** At `1280x800` on `/admin/settings/clinical-practice-types` (separate component CSS), its own tab bar remains single-row scrollable without wrapping. Documented without expanding scope beyond Announcements.

---

## 8. Data-Safety Findings for `PROBE_409_*` (#36)

Read-only queries against `careid_integration_db`:
- `c8f0c30a-4e04-42e6-bc3e-a993e6a3327f` | `PROBE_409_89782` | `Probe 409 Custom Type` | `ACTIVE` | `HUMAN_HEALTHCARE` | `is_canonical: f` | `is_deleted: f` | `created_at: 2026-11-24 16:56:29.789`
- `108999c5-9e85-489f-8c77-285377750ea6` | `PROBE_FK_1795541237103` | `Probe FK Type` | `ACTIVE` | `HUMAN_HEALTHCARE` | `is_canonical: f` | `is_deleted: f` | `created_at: 2026-11-24 17:27:17.11`
- **Creator:** `55332dd3-139c-4122-a566-ae1b30a2bab6` (`admin@careid.test`, `+16505550002`).
- **Foreign-key / code references:** `SELECT count(*) FROM doctor_profiles WHERE clinical_practice_type IN ('PROBE_409_89782', 'PROBE_FK_1795541237103')` returned **`2`** (`PROBE_409_89782` is referenced by active doctor profile(s)).
- **Action taken:** None (strictly preserved database and visibility rules; requires explicit approval to reassign doctor references and archive/soft-delete).

---

## 9. Before / After Behavior

| Bug | Before | After |
|---|---|---|
| **#34** | `/admin/legal/*` highlighted `CMS Content`. | `CMS Content` is inactive on Legal routes (direct, refresh, Back/Forward) and active only on `/admin/cms`. |
| **#35** | Announcements tabs clipped on `1280x800` / mobile. | All 7 tabs wrap cleanly and remain clickable with zero horizontal overflow. |
| **#36** | `PROBE_409_89782` & `PROBE_FK_1795541237103` visible. | Preserved safely; documented FK references (`2` doctor_profiles) for approval. |
| **#37** | High Priority Tasks `Action` column clipped at `1280x800`; card `40px` at `393x852`. | All 5 columns + buttons visible at `1920x1080` & `1280x800`; full-width stacked card at `393x852`. |
| **#38** | Pet Vault search required pressing Enter. | Debounced search-as-you-type updates table automatically on typing & clearing. |
| **#39** | Pre-login requests / stale login title. | Verified clean: empty login inputs, 0 pre-login 401/403s, accurate titles on login/logout. |

---

## 10. Unit and Integration Test Results

- `npm run lint` (`oxlint` in `D:\careid\Admin_web`): **0 errors** (411 pre-existing warnings).
- `npm run build` (`tsc -b && vite build` in `D:\careid\Admin_web`): **0 errors**, built in 2.45s.
- Docker rebuild: `docker compose -f D:\careid\docker-compose.integration.yml up -d --build --no-deps admin-web` succeeded cleanly.

---

## 11. Browser Screenshots & Evidence

- Latest verification screenshot: `C:/Users/biswa/.gemini/antigravity/brain/5ca46284-2234-4c89-8f0e-ee56051cd926/browser_evidence/5e295951-8f4a-4b04-bf80-ac45b47305cc/final_step_55.png`

---

## 12. Responsive Verification

- **`1920x1080`:** Dashboard High Priority Tasks, Announcements 7-tab bar, Legal routes, Pet Vault search, and regressions (#24–#33) verified with 0 clipping/overflow.
- **`1280x800`:** High Priority Tasks all 5 columns + `Process`/`Review` buttons visible without clipping; Announcements 7 tabs wrap cleanly to 2 rows with 0 horizontal overflow.
- **`393x852`:** High Priority Tasks stacks cleanly at `354.4px` full card width below KPIs with `Quick Actions` and `System Logs` stacked below; Announcements tabs stack cleanly with 0 horizontal overflow.

---

## 13. Authentication / Network Verification

- Unauthenticated `/`: `document.title` = `"CareID Admin Portal — Secure Login"`, empty inputs, **0** HTTP 401/403 requests, `/admin/dashboard` redirects to `/`.
- Authenticated session + regressions (#24–#33, Photo Persistence): **0** console errors, **0** HTTP 4xx/5xx API requests.

---

## 14. Remaining Limitations

- **#36 (`PROBE_409_89782`, `PROBE_FK_1795541237103`):** Intentionally not deleted or hidden without explicit approval because `doctor_profiles` holds `2` references to these practice type codes.
