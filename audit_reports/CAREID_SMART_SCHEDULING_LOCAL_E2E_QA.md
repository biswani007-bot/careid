# CareID — Smart Scheduling Local Integration & End-to-End QA

**Date:** 2026-12-19  
**Device:** `0025565BN000479` (connected, authorized, USB reverse `tcp:3001 -> tcp:3001`)  
**Production Status:** **HOLD — Not Deployed / Not Modified**

---

## 1. Local Docker Environment & Recovery

- Docker Engine `29.10.1` restored cleanly with zero volume resets.
- Active healthy containers:
  - `careid-integration-backend` (`127.0.0.1:3001->3000/tcp`) — **healthy**
  - `careid-integration-postgres` (`127.0.0.1:5433->5432/tcp`) — **healthy**
  - `careid-integration-doctor-web` (`127.0.0.1:5173->80/tcp`) — **healthy** (HTTP `200`)
  - `careid-integration-admin-web` (`127.0.0.1:5174->80/tcp`) — **healthy** (HTTP `200`)
  - `careid-integration-clamav` — **healthy**
- `http://localhost:3001/api/v1/health` → **HTTP `200`** (`status: "ok"`).
- Unauthenticated `GET /api/v1/queue/sessions/...` → **HTTP `401`**.

---

## 2. Database Backup, Migration & Real Bug Caught

- **Backup:** `D:\careid\local_backups\careid_integration_smart_sched_*.sql` (`81,534,832` bytes).
- **Migration Applied:** `20261219180000_add_smart_scheduling_queue/migration.sql` (strictly additive — all `ALTER TABLE`, `CREATE INDEX`, `CREATE TABLE` succeeded cleanly).
- **Row Counts (Pre-Migration → Post-Migration → Post-E2E Cleanup):**
  - `appointments`: `119` → `119` → **`119`**
  - `generated_slots`: `362` → `362` (`362` defaulted to `FIXED_SLOT`) → **`362`**
  - `medical_records`: `248` → `248` → **`248`**
  - `queue_audit_events`: `N/A` → `0` → **`0`**
- **Real Bug Caught & Fixed During Live Testing:**
  - `PatientProfile` does **not** have an `isDeleted` column in `schema.prisma`, so `patientProfile.findFirst({ where: { ..., isDeleted: false } })` would have thrown a Prisma runtime error on live booking/status/WebSocket checks.
  - Removed `isDeleted: false` from those 4 `patientProfile.findFirst` queries in:
    - `backend/src/modules/schedule/application/use-cases/queue-engine.service.ts`
    - `backend/src/modules/schedule/application/use-cases/queue.gateway.ts`
  - Rebuilt and restarted `careid-integration-backend` (`1m26s`).

---

## 3. Live End-to-End API, Concurrency & Privacy Verification (`smart_sched_e2e.mjs`)

| Step | Test | Result |
| --- | --- | --- |
| 1 | `POST /api/v1/schedules/me/slots` (`CONSULTATION_WINDOW`, `10:00–13:00`, `maxCapacity=10`) | **PASS (`201 Created`)** |
| 2 | 10 sequential `POST /api/v1/queue/book` calls | **PASS (`10` booked, unique queue numbers `1..10`)** |
| 3 | 11th booking against full window | **PASS (`409 Conflict`)** |
| 4 | Cancel 1 booking (`POST /queue/sessions/:slotId/entries/:apptId/cancel`) | **PASS (`200`, `bookedCount=9`)** |
| 5 | Concurrent race: 2 simultaneous bookings for the 1 remaining spot | **PASS (`[201, 409]` — atomic `FOR UPDATE` lock)** |
| 6 | Dynamic queue controls (`reorder`, `delay +15m`, `start`, `complete`, `advisory`) | **PASS (all `200`, `advisorySource: DETERMINISTIC_FALLBACK`)** |
| 7 | Patient privacy (`ownStatus`, disclaimer present, reading another patient's status) | **PASS (`ownStatus: 200`, `hasDisclaimer: true`, `otherBlocked: true` / `403`)** |
| 8 | Immutable audit trail (`GET /queue/sessions/:slotId/audit`) | **PASS (`32` events persisted)** |
| 9 | Cleanup synthetic E2E slot & appointments | **PASS (all existing DB counts unchanged)** |

---

## 4. Physical Android Device (`0025565BN000479`) Build, Install & Launch

| App | Package | VersionCode | Size | API Target | Install (`adb install -r`) | Launch & Capture |
| --- | --- | --- | --- | --- | --- | --- |
| Doctor App | `com.careid.doctor` | `2010` | `41.5 MB` | `http://127.0.0.1:3001/api/v1` (`USE_LOCAL_BACKEND=true`) | **Success** (data preserved) | **Running (`pid 21262`)** · `doctor_app_launch.png` (`850 KB`) |
| Patient App | `com.example.care_id_doctor_app` | `10` | `51.7 MB` | `http://127.0.0.1:3001/api/v1` (`USE_LOCAL_BACKEND=true`) | **Success** (data preserved) | Launched (`patient_app_launch.png`) |

Screenshots staged under:
- `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\doctor_app_launch.png`
- `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\patient_app_launch.png`

---

## 5. Remaining Notes Before Production Release

1. **Interactive UI walkthrough on device:** APKs are installed, launched, and connected via USB reverse `3001`; authenticated interactive tap-through screenshots (doctor window creation, Live Queue controls, patient booking & ETA card) can be captured once signed into local test accounts on the device.
2. **Production migration safety:** When approved, back up production PostgreSQL (`161.97.89.183`), export `DATABASE_URL` from `.env`, apply `20261219180000_add_smart_scheduling_queue/migration.sql` with `psql -v ON_ERROR_STOP=1`, mark applied with `prisma migrate resolve`, rebuild, and `pm2 restart careid-backend`.
3. **Production remains on HOLD** — no production modifications were made.
