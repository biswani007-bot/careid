# CareID — Admin Dashboard & Patients Directory Count Consistency Report

**Date:** 15 December 2026  
**Environment:** Local Docker Integration (`http://localhost:5174` / API `http://localhost:3001/api/v1` / PostgreSQL `careid_integration_db`)  
**Viewport Tested:** `1280 × 800`  
**Status:** **FIXED & VERIFIED LIVE**

---

## 1. Root Cause

Admin Dashboard Card 1 previously queried `statsQuery.data?.totalPatients` (`patient_profiles` table total = **`695`**), whereas Patients Directory used the authoritative patient-account population (`DISTINCT users WHERE hasRole('PATIENT') OR EXISTS(patient_profiles)` = **`779`**).

---

## 2. Exact Set Reconciliation (`779 - 695 = 84`)

| Set | Count | Formula |
|---|---:|---|
| `PATIENT` role **∩** `patient_profiles` (Intersection) | **`689`** | Both role and profile |
| `PATIENT` role **−** `patient_profiles` (Role only, no profile) | **`84`** | Accounts without a profile row |
| `patient_profiles` **−** `PATIENT` role (Profile only, no role) | **`6`** | 5 `PENDING` + 1 `VERIFIED` (`f8e84fde-...`, `DOCTOR,VETERINARIAN`) |
| Total `patient_profiles` | **`695`** | `689 + 6` |
| Total `PATIENT`-role users | **`773`** | `689 + 84` |
| **Union (`Total Patients`)** | **`779`** | **`689 + 84 + 6`** |

---

## 3. Fix Applied

Instead of renaming `695` or hardcoding `779`, **Admin Dashboard Card 1** and its **CSV export** were wired directly to the exact same shared authoritative TanStack Query hook used by Patients Directory:

- `D:\careid\Admin_web\src\components\dashboard\AdminDashboard.tsx` (`usePatientsQuery({ page: 1, limit: 1 })` → `patientsQuery.data?.kpis?.totalPatients`, also refreshed on Dashboard `Refresh`)
- `D:\careid\Admin_web\src\i18n\locales\en.json` (`dashboard.kpi.totalPatients`: `"TOTAL PATIENTS"`)

*(Zero backend, schema, OTP `123456`, or DB record modifications.)*

---

## 4. Live Browser Verification (`1280 × 800`)

| Check | Result |
|---|---|
| `/admin/dashboard` Card 1 | **`TOTAL PATIENTS: 779`** (`+660`) |
| Dashboard CSV (`careid_admin_dashboard_2026-12-15.csv` line 2) | **`"KPI","Total Patients","779","New this month: 660"`** |
| `/admin/patients` KPIs | `Total Patients: 779`, `Verified Patients: 6`, `Pending Verification: 773`, `Inactive Accounts: 1` |
| Console Errors | **`0`** |
| Failed Network Requests (`status >= 400`) | **`0`** (50 requests observed) |
| Horizontal Page Overflow | **`0`** |
| Host-verified screenshot | `browser_evidence/35f264ca-418d-4488-a8bf-c01e5ae605f1/final_step_11.png` |
