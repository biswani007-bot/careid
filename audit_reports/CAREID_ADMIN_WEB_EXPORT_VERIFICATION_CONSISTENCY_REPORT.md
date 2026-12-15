# CareID Admin Web — Dashboard Export & User Verification Consistency Report

**Date:** 15 December 2026  
**Environment:** Local Docker Integration (`http://localhost:5174` / API `http://localhost:3001/api/v1` / PostgreSQL `careid_integration_db`)  
**Browser Viewport:** `1920 × 1080`  
**Status Summary:** **ALL 4 ITEMS INVESTIGATED & VERIFIED**

---

## 1. Executive Summary (Simple Hinglish)

| Bug | Issue | Status | Summary |
|---|---|---|---|
| **BUG 1** | Dashboard High Priority Tasks CSV export (`Task Type = TASK`, blank Title/Detail) | **FIXED** | Ab CSV me actual `Referral Review` / `OCR Verification`, `Title / Entity`, `Submitted + Priority`, aur `Status` export hota hai (**0** generic `TASK` rows, `64/64` exact match). |
| **BUG 2** | Verified Doctors showing `Pending` in Users Directory | **FIXED (Forward Sync) + Legacy Reconciliation Plan** | `verifyDoctor()` ab `users.account_verification_status = 'VERIFIED'` bhi update karta hai. 12 purane verified doctors (6 Human + 6 Vet) bina approval bulk-update nahi kiye gaye — neeche safe SQL diya hai. |
| **BUG 3** | Verified Patients showing `Pending` in Users Directory | **EXPECTED BEHAVIOR** | `patientService.ts` aur `userService.ts` dono already same authoritative field `users.account_verification_status` padhte hain. 665 `COMPLETED` + 6 `ACTIVE` legacy profiles pre-migration accounts hain. |
| **BUG 4** | Users Directory verification badges & KPIs | **VERIFIED** | `TOTAL: 879`, `ACTIVE: 878`, `INACTIVE: 1`, `PENDING: 874` DB se 100% match karte hain. |

---

## 2. Exact Root Causes & Files Changed

### BUG 1 — Dashboard High Priority Tasks CSV
- **Root Cause:** `handleExportDashboardData()` galat field names padh raha tha (`(task as any).type || 'TASK'`, `title`, `subtitle`), jabki `PriorityTaskItem` interface me real fields `taskType`, `entity`, `submittedAt`, `priority`, aur `status` hain.
- **File Changed:** `D:\careid\Admin_web\src\components\dashboard\AdminDashboard.tsx`
- **Fix:** Export handler ko real `PriorityTaskItem` properties se wire kiya gaya (proper CSV quoting, zero redirect, zero `TASK` placeholder).

### BUG 2 — Doctor Approval Workflow Sync
- **Root Cause:** `backend/src/modules/doctor/application/use-cases/doctor.service.ts` ka `verifyDoctor()` sirf `doctor_profiles.verification_status = 'VERIFIED'` aur role assign karta tha, lekin `users.account_verification_status` ko `PENDING` hi chhod deta tha.
- **File Changed:** `D:\careid\backend\src\modules\doctor\application\use-cases\doctor.service.ts`
- **Fix:** `verifyDoctor()` me idempotent `prisma.user.updateMany` add kiya jo `accountVerificationStatus !== 'VERIFIED'` hone par `VERIFIED`, `accountVerifiedAt`, `accountVerificationMethod: 'ADMIN'`, aur `accountVerifiedById` set karta hai.

### BUG 3 & BUG 4 — Patient & Users Directory Mapping
- **Investigation:** Dono directories (`patientService.ts:264–272` aur `userService.ts:314,375`) already `users.account_verification_status` use karti hain. Koi bulk DB update nahi kiya gaya.

---

## 3. Dashboard CSV Before vs After

### Before
- `Task Type` har row me generic `"TASK"` aa raha tha aur `Title` / `Detail` columns blank the.

### After (Live Downloaded File: `careid_admin_dashboard_2026-12-15_1.csv`, `7,761` bytes, `73` lines)
```csv
Section,Metric,Value,Detail
"KPI","Verified Patients","694","New this month: 659"
"KPI","Verified Doctors","12","New this month: 6"
"KPI","Active Users (Now)","8","Concurrent online"
"KPI","Pending OCR Reviews","72","Attention Required"
"KPI","Pending Referrals","14","Pending Triage"
"KPI","Actionable High Priority Tasks","64","Live Queue"

Task Type,Title / Entity,Detail,Status
"Referral Review","REF-2026-00018 — Cardiology","Submitted: Dec 05, 10:21 AM | Priority: Urgent","Pending"
"OCR Verification","Batch #351b09c0 — INSURANCE DOCUMENT","Submitted: Dec 05, 06:42 AM | Priority: High","Under Review"
"OCR Verification","Batch #896d00f7 — MEDICAL REPORT","Submitted: Dec 05, 02:49 AM | Priority: High","Under Review"
"OCR Verification","Batch #ac303116 — UNKNOWN","Submitted: Dec 05, 02:49 AM | Priority: High","Under Review"
"OCR Verification","Batch #0a35ea14 — Prescription","Submitted: Dec 05, 02:49 AM | Priority: High","Under Review"
"OCR Verification","Batch #c5a326a3 — UNKNOWN","Submitted: Dec 05, 02:49 AM | Priority: High","Under Review"
```

---

## 4. Cross-Directory Verification Matrix

| Account (Non-Sensitive) | Role | `users.account_verification_status` | Profile Verification / Status | Users Directory | Role Directory | Consistent? | Classification |
|---|---|---|---|---|---|---|---|
| `QA-ADMIN-E2E-20261215 User` (`PAT-332688`) | `PATIENT` | `VERIFIED` | `DRAFT` | `Verified` | `Verified` (`Patients`) | **YES** | Consistent |
| `QA-ADMIN-E2E-20261215 Patient` (`PAT-494381`) | `PATIENT` | `PENDING` | `DRAFT` | `Pending` | `Pending` (`Patients`) | **YES** | Consistent |
| `QA-ADMIN-E2E-20261215 Doctor` (`DOC-360-561823`) | `DOCTOR` (`HUMAN`) | `PENDING` | `VERIFIED` | `Pending` | `Verified` (`Doctors`) | **NO** | Legacy pre-fix row (approved before `verifyDoctor` sync) |
| `QA-ADMIN-E2E-20261215 Vet` (`DOC-360-628165`) | `VETERINARIAN` | `PENDING` | `VERIFIED` | `Pending` | `VERIFIED` (`Vet Doctors`) | **NO** | Legacy pre-fix row |
| 6 Human Verified Doctors (DB aggregate) | `DOCTOR` (`HUMAN`) | `PENDING` | `VERIFIED` | `Pending` | `Verified` | **NO** | Legacy pre-fix rows (`verifyDoctor` sync now fixed for future approvals) |
| 6 Vet Verified Doctors (DB aggregate) | `VETERINARIAN` | `PENDING` | `VERIFIED` | `Pending` | `VERIFIED` | **NO** | Legacy pre-fix rows |
| 31 Human + 25 Vet Pending Doctors (DB aggregate) | `DOCTOR` / `VET` | `PENDING` | `PENDING` | `Pending` | `Pending` | **YES** | Consistent |
| 665 `COMPLETED` + 6 `ACTIVE` Legacy Patients | `PATIENT` | `PENDING` | `COMPLETED` / `ACTIVE` | `Pending` | `Pending` (`Patients`) | **YES** | Expected independent state (pre-migration accounts) |

### Optional Safe Legacy Reconciliation SQL (Not Executed — Approval Required)
```sql
-- Only syncs the 12 already-admin-verified doctor profiles to users.account_verification_status = 'VERIFIED'
UPDATE users u
SET account_verification_status = 'VERIFIED',
    account_verified_at = COALESCE(dp.verified_at, NOW()),
    account_verification_method = 'ADMIN'
FROM doctor_profiles dp
WHERE dp.user_id = u.id
  AND dp.deleted_at IS NULL
  AND dp.verification_status = 'VERIFIED'
  AND u.account_verification_status <> 'VERIFIED';
```

---

## 5. Build, Tests & Browser Verification

- **`Admin_web` Build (`npm run build`):** **PASS** (exit `0`)
- **`backend` Unit Tests (`jest doctor.service.spec.ts`):** **46 / 46 PASS**
- **Docker Rebuild (`--no-deps backend admin-web`):** **PASS** (both healthy, PostgreSQL untouched)
- **Browser (`http://localhost:5174`, `1920 × 1080`):**
  - Console errors: **`0`**
  - Failed network requests post-refresh: **`0`**
  - Host-verified screenshot: `browser_evidence/0422efe4-d9fd-4dc4-94b8-80516ff3eff9/final_step_25.png`

---

## 6. Remaining Items

- **12 legacy verified doctor rows** remain `PENDING` in `users.account_verification_status` until approved for reconciliation using the SQL above.
- **No other P0/P1 blockers** in Dashboard Export or Users/Patients/Doctors/Vet verification mappings.
