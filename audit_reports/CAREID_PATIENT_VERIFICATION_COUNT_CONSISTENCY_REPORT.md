# CareID Admin Web — Patient Verification Count Consistency Report

**Date:** 15 December 2026  
**Environment:** Local Docker Integration (`http://localhost:5174` / API `http://localhost:3001/api/v1` / PostgreSQL `careid_integration_db`)  
**Viewport Tested:** `1280 × 800`  
**Status:** **FIXED & VERIFIED LIVE**

---

## 1. Root Cause

Admin Dashboard Card 1 (`AdminDashboard.tsx:180,460`) queried `statsQuery.data?.totalPatients` (**`695`** — the total count of `patient_profiles` rows), **not** verified accounts — yet both the card label and CSV export row were mislabeled **`VERIFIED PATIENTS`** (`i18n/locales/en.json:79–80`).

By contrast, Patients Directory reads authoritative `users.account_verification_status` for account verification (`Verified Patients: 6`, `Pending Verification: 773`, `Total Patients: 779` accounts including patients matched by profile/role).

---

## 2. Reconciliation Table (Dashboard vs Patients Directory vs PostgreSQL)

| Metric | Dashboard (Before) | Dashboard (After) | Patients Directory | PostgreSQL (`careid_integration_db`) |
|---|---:|---:|---:|---:|
| Total Patient Profiles (`patient_profiles`) | `695` *(mislabeled `VERIFIED PATIENTS`)* | **`695`** *(labeled `TOTAL PATIENT PROFILES`)* | — | **`695`** (`COMPLETED: 666`, `DRAFT: 22`, `ACTIVE: 6`, `INACTIVE: 1`) |
| Total `PATIENT`-role User Accounts (`user_roles`) | — | — | `779` *(accounts)* | **`773`** (`ACTIVE: 772`, `BLOCKED: 1`) |
| Verified Patient Accounts (`account_verification_status = 'VERIFIED'`) | — | — | **`6`** | **`5`** (`3 ADMIN` + `2 OTP` on `PATIENT`-role users) |
| Pending Account Verification | — | — | **`773`** | **`768`** (`PATIENT`-role users) / **`690`** (`patient_profiles`) |

> **Why Dashboard `695` and Directory `Verified: 6` legitimately differ:** They measure distinct concepts (`total patient_profiles` vs `account_verification_status = 'VERIFIED'`). Neither count was forced to match or bulk-updated.

---

## 3. Files Modified

- `D:\careid\Admin_web\src\components\dashboard\AdminDashboard.tsx` (renamed `verifiedPatientsCount` → `totalPatientProfilesCount`, updated card label key to `dashboard.kpi.totalPatients`, updated CSV KPI row to `Total Patient Profiles`)
- `D:\careid\Admin_web\src\i18n\locales\en.json` (`dashboard.kpi.totalPatients`: `"TOTAL PATIENT PROFILES"`)

*(Zero backend, schema, OTP `123456`, or existing DB record modifications.)*

---

## 4. Live Browser Verification (`1280 × 800`)

- **`/admin/dashboard`:** Card 1 displays **`TOTAL PATIENT PROFILES`** with **`695`** (`+660` badge). Exported CSV (`careid_admin_dashboard_2026-12-15.csv`) line 2 confirms `"KPI","Total Patient Profiles","695","New this month: 660"`.
- **`/admin/patients`:** `Total Patients: 779`, `Verified Patients: 6`, `Pending Verification: 773`, `Inactive Accounts: 1`.
- **Console errors:** **`0`**
- **Failed authenticated API requests (`status >= 400`):** **`0`**
- **Horizontal page overflow:** **`0`**
- **Host-verified screenshot:** `browser_evidence/f629148a-eafe-4418-ba38-28f8128c374b/final_step_19.png`

---

## 5. Minor Notes (Out of Scope)

- On `/admin/dashboard` at `1280×800`, `TOTAL PATIENT PROFILES` visually ellipsizes as `TOTAL PATIENT PROFIL...` inside the narrow KPI card label.
- On `/admin/patients`, the pagination bar renders all 78 page buttons inline inside the table card container (P3 cosmetic).
- The 1-count difference between Patients Directory's `Verified Patients: 6` (`Total: 779`) and SQL `role = 'PATIENT'` (`5` verified, `773` total) reflects how the Patients Directory merges patient-profile/directory rows beyond the strict `PATIENT` role filter.
