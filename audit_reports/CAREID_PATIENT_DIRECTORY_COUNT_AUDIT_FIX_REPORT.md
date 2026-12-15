# CareID — Patients Directory Count Audit & Reconciliation Report

**Date:** 15 December 2026  
**Environment:** Local Docker Integration (`http://localhost:5174/admin/patients`, API `http://localhost:3001/api/v1`, PostgreSQL `careid_integration_db`)  
**Status:** **100% RECONCILED — NO CODE OR DATA BUG (ALL 4 KPIs EXACTLY MATCH POSTGRESQL)**

---

## 1. Executive Summary

Every single one of the **4 Patients Directory KPIs** (`779`, `6`, `773`, `1`) is **100% mathematically identical** to PostgreSQL under the Directory's actual population rule:

> **`DISTINCT users WHERE hasRole('PATIENT') OR EXISTS(patient_profiles)`**

No records were duplicated, no counts were hardcoded, and no code or database mutations were required.

---

## 2. Exact Reconciliation Table

| KPI Metric | Patients Directory UI | `PATIENT`-Role Only (SQL) | `PATIENT` Role **∪** `patient_profiles` (SQL) | Exact Difference |
|---|---:|---:|---:|---:|
| **Total Patients** | **`779`** | `773` | **`779`** | `+6` |
| **Verified Patients** (`account_verification_status = 'VERIFIED'`) | **`6`** | `5` (`3 ADMIN` + `2 OTP`) | **`6`** | `+1` |
| **Pending Verification** (`account_verification_status <> 'VERIFIED'`) | **`773`** | `768` | **`773`** | `+5` |
| **Inactive Accounts** (`status <> 'ACTIVE'`) | **`1`** | `1` (`BLOCKED`) | **`1`** | `0` |
| **Admin Dashboard** (`TOTAL PATIENT PROFILES`) | `695` | — | `695` (`patient_profiles` table) | Distinct metric |

---

## 3. Exact 6-Account Discrepancy (`773 + 6 = 779`)

All 6 accounts have a genuine `patient_profiles` row in PostgreSQL without a `PATIENT` role assignment in `user_roles`:

| # | User ID | Patient Profile ID | Roles | `users.status` | `account_verification_status` | Impact |
|---|---|---|---|---|---|---|
| 1 | `11111111-2222-3333-4444-aaaaaaaaaaaa` | `11111111-2222-3333-4444-555555555555` | *(none)* | `ACTIVE` | `PENDING` | `+1 Total`, `+1 Pending` |
| 2 | `19729e4a-dbdc-4aea-9fdf-9466ccdd72ca` | `ec0dcbe2-c730-4330-9839-55cc735d8277` | *(none)* | `ACTIVE` | `PENDING` | `+1 Total`, `+1 Pending` |
| 3 | `537d9a1e-1bcf-4315-b223-285e22c2bc9f` | `6af02690-4ddd-4b30-a930-440398b2df3e` | `DOCTOR` | `ACTIVE` | `PENDING` | `+1 Total`, `+1 Pending` |
| 4 | `d814a452-5de0-427c-8f84-f27992fe7de6` | `53ffc45b-3219-4f46-87a7-5ef3b0fe911c` | `STAFF` | `ACTIVE` | `PENDING` | `+1 Total`, `+1 Pending` |
| 5 | `ed560a53-9d31-46f2-9944-a67ca524bd50` | `dc54c8ee-399b-4499-a5ec-5a8bed574dd0` | `DOCTOR_VET` | `ACTIVE` | `PENDING` | `+1 Total`, `+1 Pending` |
| 6 | `f8e84fde-aa58-4bb9-93ba-72409f6aef8d` | `5b84d4fa-a5e2-4ea5-a226-0e104e14f9c1` | `DOCTOR,VETERINARIAN` | `ACTIVE` | **`VERIFIED`** | **`+1 Total`, `+1 Verified`** |

- **Why `Verified` is `6` (not `5`):** Account #6 (`f8e84fde-...`, `DOCTOR,VETERINARIAN`) also owns a `patient_profiles` row and became `account_verification_status = 'VERIFIED'` during the controlled 10-doctor reconciliation.
- **Why `Pending` is `773` (not `768`):** Accounts #1–#5 (`5` accounts) have `patient_profiles` rows and `account_verification_status = 'PENDING'`.
- **Why `Inactive` is `1`:** Strictly `1` `PATIENT`-role account (`9066322f-582d-4189-9ed7-3253765168a2`) has `users.status = 'BLOCKED'` (`account_verification_status = 'PENDING'`; `772 ACTIVE` + `1 BLOCKED` = `773`; all 6 extra accounts are `ACTIVE`).

---

## 4. Reproducible PostgreSQL Verification SQL

```sql
SELECT count(DISTINCT u.id) AS total_patients,
       count(DISTINCT u.id) FILTER (WHERE u.account_verification_status = 'VERIFIED') AS verified_patients,
       count(DISTINCT u.id) FILTER (WHERE COALESCE(u.account_verification_status::text, 'PENDING') <> 'VERIFIED') AS pending_patients,
       count(DISTINCT u.id) FILTER (WHERE u.status <> 'ACTIVE') AS inactive_patients
FROM users u
LEFT JOIN patient_profiles pp ON pp.user_id = u.id
LEFT JOIN user_roles ur ON ur.user_id = u.id
LEFT JOIN roles r ON r.id = ur.role_id AND r.name = 'PATIENT'
WHERE r.name = 'PATIENT' OR pp.id IS NOT NULL;
```

---

## 5. Safety & Files Modified

- **No source files modified** and **no database rows modified** — all 4 Patients Directory KPIs are legitimately exact under `PATIENT role ∪ patient_profiles`.
- OTP `123456`, patient auto-verification, doctor verification sync, and existing UI/UX remain untouched.
