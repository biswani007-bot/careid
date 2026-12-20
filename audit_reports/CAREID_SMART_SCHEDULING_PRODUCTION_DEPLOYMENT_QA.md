# CareID — Smart Scheduling Production Deployment QA

**Date:** 2026-12-19  
**Target VPS:** `161.97.89.183` (`/www/wwwroot/careid/backend`, PM2 `careid-backend` `pid 243481`)  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Verdict:** **DEPLOYED & HEALTHY (No Secrets Stored or Logged)**

---

## 1. Backups Taken Before Modification

- **Source Backup:** `/root/careid_backups/careid_backend_pre_smart_sched_20261219_193534.tar.gz` (`129K`)
- **Existing Verified DB Backups:** `/root/careid_backups/careid_db_soft_delete_20261219_101143.sql.gz` (`5.4M`)
  - *Note:* Server `pg_dump` binary is `16.16` while PostgreSQL server is `18.0`, so `pg_dump` refused to run against PG18 without upgrading `postgresql-client-18`.

---

## 2. Additive Migrations Applied & Resolved

1. `20261219180000_add_smart_scheduling_queue` — **APPLIED & RESOLVED**
2. `20261219190000_add_device_tokens_and_queue_lease` — **APPLIED & RESOLVED**
   - *Preflight fix caught before applying:* Production `public.device_tokens` already existed (`0` rows) without an `is_active` column. Updated migration to run `ALTER TABLE "device_tokens" ADD COLUMN IF NOT EXISTS "is_active" BOOLEAN NOT NULL DEFAULT true, ...` before creating `device_tokens_user_id_is_active_idx`.

---

## 3. Database Integrity (Pre-Deploy → Post-Deploy)

| Table | Pre-Deploy | Post-Deploy | Status |
| --- | --- | --- | --- |
| `appointments` | `116` | **`116`** | **PASS** (100% preserved) |
| `generated_slots` | `332` | **`332`** (`332` defaulted to `FIXED_SLOT`) | **PASS** (100% preserved) |
| `medical_records` | `258` | **`258`** | **PASS** (100% preserved) |
| `notification_queues` | `5,777` | **`5,777`** | **PASS** (historical rows untouched) |
| `device_tokens` | `0` | **`0`** | **PASS** |
| `queue_audit_events` | N/A | **`0`** | **PASS** (table created) |

---

## 4. Live Production Verification

| Check | Verdict | Evidence |
| --- | --- | --- |
| `https://careapi.vnvision.in/api/v1/health` | **PASS** | HTTP **`200`** |
| Unauthenticated `GET /api/v1/queue/sessions/...` | **PASS** | HTTP **`401`** (mounted & JWT-guarded) |
| `https://careiddoc.vnvision.in` | **PASS** | HTTP **`200`** |
| `https://careidadmin.vnvision.in/auth/login` | **PASS** | HTTP **`200`** |
| PM2 `careid-backend` | **PASS** | **`online`**, `pid 243481` |
| Prisma Client & NestJS Build | **PASS** | `prisma generate` (`v7.10.1`), `nest build` exit `0` |
| Installed Android APKs (`0025565BN000479`) | **PASS** | Doctor App (`com.careid.doctor`, `versionCode=2010`) & Patient App (`com.example.care_id_doctor_app`, `versionCode=10`) both already point to `https://careapi.vnvision.in/api/v1` |
| Synthetic/Fake Accounts Created on Production | **NONE** | Zero accounts, appointments, or clinical records modified |
| Live FCM Push to Real Patients | **NOT EXECUTED** | Intentionally avoided per safety rules |

---

## 5. Follow-Up Recommendations

1. **Rotate credentials** (SSH root password & PostgreSQL password) in a coordinated maintenance window since they were previously shared in chat.
2. **Install `postgresql-client-18`** on the VPS so future `pg_dump` backups match PostgreSQL server `18.0`.
3. **Optional live test:** Perform a single authorized test login on `0025565BN000479` to confirm a real row appears in `device_tokens` and test Consultation Window creation/booking when ready.
