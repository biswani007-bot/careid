# CareID Admin Web — PDF Bugs #24, #25, and #26 Fix & Verification Report

**Date:** 2026-12-15  
**Scope:** CareID Admin Web (`D:\careid\Admin_web`) local integration (`http://localhost:5174`, `careid-local-integration`)  
**Status:** PASS (All 3 bugs fixed, built, deployed to `careid-integration-admin-web`, and verified in real browser across `1920x1080`, `1280x800`, and `393x852`)

---

## A. Summary of Bugs Fixed

| Bug # | Title | Root Cause | Resolution | Status |
|---|---|---|---|---|
| **#24** | Duplicate Dropdown Arrows | Affected `<select>` fields in Users, Patients, Doctors, Facilities, and Announcements rendered a custom chevron overlay (`<ChevronDown>`, `<img className="facility-select-chevron">`, or CSS `background-image` SVG) alongside the native `<select>` indicator, which remained visible in the WebView/Chromium rendering path even with `appearance: none`. | Removed the duplicate custom chevron overlays and CSS `background-image` chevrons on those `<select>` controls and restored native `<select>` rendering (`padding-right: 14px`–`17px`), guaranteeing **exactly one** dropdown arrow per `<select>` across all browsers and viewports. | **PASS** |
| **#25** | Incorrect Browser Page Title | `Admin_web/index.html` set a static `<title>CareID Admin Portal — Secure Login</title>` with no route-level `document.title` synchronization after login. | Added `getAdminPageTitle(pathname)` and `RouteTitleUpdater` inside `<BrowserRouter>` in `src/App.tsx` to update `document.title` on every route change, back/forward navigation, and logout. | **PASS** |
| **#26** | Incorrect My Profile Breadcrumb | `AdminProfileInformation.tsx` hardcoded `MedVault` as the root breadcrumb button label instead of `CareID`. | Updated the breadcrumb label from `MedVault` to `CareID` while preserving link styling and navigation to `/admin/dashboard`. | **PASS** |

---

## B. Files Modified

All changes were strictly scoped to `D:\careid\Admin_web\src`:

1. **Bug #24 (Duplicate Dropdown Arrows):**
   - `Admin_web/src/components/users/AdminCreateUser.tsx` & `AdminCreateUser.css` — removed `<span className="create-user-select-arrow"><ChevronDown /></span>`, unused `ChevronDown` import, and `appearance: none` / `-webkit-appearance: none` on `.create-user-select`.
   - `Admin_web/src/components/patients/AdminPatientRegistration.tsx` & `AdminPatientRegistration.css` — removed `<div className="patient-reg-icon-right"><ChevronDown /></div>`, unused `ChevronDown` import, and `appearance: none` / `-webkit-appearance: none` on `.patient-reg-select`.
   - `Admin_web/src/components/doctors/AdminAddDoctor.css` — removed `appearance: none` and CSS `background-image` SVG chevron on `.add-doctor-select`.
   - `Admin_web/src/components/facilities/AdminAddFacility.tsx` & `AdminAddFacility.css` — removed all 6 `<img src={iconDropdownChevron} className="facility-select-chevron" />` elements, unused `iconDropdownChevron` import, and `appearance: none` / `-webkit-appearance: none` on `.facility-select`.
   - `Admin_web/src/components/facilities/AdminFacilityDirectory.css` — removed `appearance: none` and CSS `background-image` SVG chevron on `.facilities-filter-select`.
   - `Admin_web/src/components/settings/AdminSystemSettingsAnnouncements.tsx` & `AdminSystemSettingsAnnouncements.css` — removed `<ChevronDown className="form-select-icon" />` inside `.form-select-wrap` on `#announcement-priority` and `appearance: none` on `.form-select` (kept `<ChevronDown>` on `.audience-display-btn` `<button>` multi-select).
2. **Bug #25 (Route-Aware Page Titles):**
   - `Admin_web/src/App.tsx` — added `useLocation`, `getAdminPageTitle(pathname)`, and `<RouteTitleUpdater />` inside `<BrowserRouter>`.
3. **Bug #26 (My Profile Breadcrumb):**
   - `Admin_web/src/components/profile/AdminProfileInformation.tsx` — replaced `MedVault` with `CareID` at line 482.

---

## C. Build, Lint, and Container Verification

- `cd D:\careid\Admin_web; npm run lint` (`oxlint`): **0 errors** (409 pre-existing warnings, 807 files).
- `cd D:\careid\Admin_web; npm run build` (`tsc -b && vite build`): **0 errors**, built `dist/` cleanly in 2.01s.
- `docker compose -f D:\careid\docker-compose.integration.yml up -d --build --no-deps admin-web`: rebuilt and restarted only `careid-integration-admin-web` without modifying PostgreSQL, backend, OTP `123456`, or production.

---

## D. Bug #24 Verification Details (Dropdown Arrows)

Verified at **1920x1080**, **1280x800**, and **393x852 (mobile)** on `http://localhost:5174`:

| Route | `<select>` Controls Verified | Arrow Count | Interactive Selection Check |
|---|---|---|---|
| `/admin/users/create` | `role` (1) | **1** | `STAFF` -> `DOCTOR` (all 3 viewports) |
| `/admin/patients/create` | `gender` (1) | **1** | `""` -> `Female` (all 3 viewports) |
| `/admin/doctors/create` | `gender`, `clinicalPracticeType`, `specialty`, `hospital` (4) | **1 each** | `gender`: `""` -> `Female` (all 3 viewports) |
| `/admin/facilities/create` | `facilityType`, `initialAdmin`, `country`, `timezone`, `billingCurrency`, `unconfiguredPricingPolicy` (6) | **1 each** | `facilityType`: `Hospital Campus` -> `Ambulatory Surgical Center` (all 3 viewports) |
| `/admin/facilities` | status filter, type filter (2) | **1 each** | status filter: `All` -> `Active` (all 3 viewports) |
| `/admin/settings/announcements` | `#announcement-priority` (1) | **1** | `Maintenance` -> `Low` (all 3 viewports) |

---

## E. Bug #25 Verification Details (Browser Page Title)

Verified on `http://localhost:5174`:

| Route / State | Observed `document.title` |
|---|---|
| `/` (Pre-login) | `CareID Admin Portal — Secure Login` |
| `/admin/dashboard` | `CareID Admin — Dashboard` |
| `/admin/users` | `CareID Admin — User Directory` |
| `/admin/users/create` | `CareID Admin — Create User` |
| `/admin/patients` | `CareID Admin — Patients Directory` |
| `/admin/patients/create` | `CareID Admin — Register Patient` |
| `/admin/doctors` | `CareID Admin — Doctors Directory` |
| `/admin/doctors/create` | `CareID Admin — Add Doctor` |
| `/admin/veterinary-doctors` | `CareID Admin — Veterinary Doctors` |
| `/admin/facilities` | `CareID Admin — Facilities Directory` |
| `/admin/facilities/create` | `CareID Admin — Add Facility` |
| `/admin/records` | `CareID Admin — Health Records` |
| `/admin/ocr/queue` | `CareID Admin — OCR Verification Queue` |
| `/admin/referrals` | `CareID Admin — Referral Management` |
| `/admin/reports` | `CareID Admin — Reports & Analytics` |
| `/admin/settings/general` | `CareID Admin — General Settings` |
| `/admin/settings/announcements` | `CareID Admin — Announcements & Preferences` |
| `/admin/profile` | `CareID Admin — My Profile` |
| Browser Back / Forward | Updates `document.title` accurately on history navigation |
| Post-Logout (`/`) | Restores `CareID Admin Portal — Secure Login` |

---

## F. Bug #26 Verification Details (My Profile Breadcrumb)

- Visited `/admin/profile`: breadcrumb displays `CareID > Settings > Admin Profile` with zero `MedVault` text in the DOM.
- Clicking `CareID` navigates to `/admin/dashboard` (`CareID Admin — Dashboard`).
- Clicking `Settings` navigates to `/admin/settings/general` (`CareID Admin — General Settings`).

---

## G. Console & Network Health

- **Console Errors:** 0 across all tested routes and viewports.
- **Network Requests:** All route loads and API calls succeeded with no HTTP 4xx/5xx errors (one in-flight `GET /api/v1/notifications` aborted during rapid route navigation, `status: 0`).

---

## H. Regression & Scope Notes

- Existing authentication, OTP `123456`, PostgreSQL data, Backend, Doctor Web, Patient App, and Doctor App were untouched.
- No new npm packages or backend migrations were introduced.
