# CareID — Controlled Production Deployment & Live Verification Report

**Deployment Timestamp:** `2026-12-19T23:28:00+05:30` (`2026-12-19T17:58:00Z`)  
**Target Server:** `161.97.89.183` (`vmi2673411`), `/www/wwwroot/careid/backend`  
**Process Manager:** PM2 `careid-backend` (id `2`, `pid 263298`, Node `22.18.0`)  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Overall Result:** **PASS (Infrastructure, Additive Migrations, Worker, Health, Auth & Monitoring Verified)**  
**Lifecycle Mode:** **`DETERMINISTIC_BASELINE` / `GEMINI_READY_AWAITING_VALIDATION_DATA`**

---

## 1. Pre-Flight & Release Identifiers

- **Host:** Ubuntu 24.04 (`vmi2673411`), `65G` disk free, `2.3G` RAM available.
- **PostgreSQL:** `18.0` (`/www/server/pgsql/bin/postgres`).
- **Previous Production Release Backup:** `/www/wwwroot/careid/backups/careid_backend_pre_smartqueue_gemini_20261219_232525.tar.gz` (`2.5M`, SHA-256 `eb402634137908a36aec0abb348f407a99bf5c94711e96453db080a215cc7000`).
- **Previous Latest Migration:** `20261219190000_add_device_tokens_and_queue_lease`.
- **Deployed Changes:** Strictly reviewed SmartQueue schedule/queue files (`src/modules/schedule/**`), `prisma/schema.prisma`, and two additive migrations. Zero unrelated files, zero Flutter/Web deployments, zero credential changes.

---

## 2. Database Backup Verification

| Check | Status | Evidence |
|---|---|---|
| Timestamped `pg_dump` (v18.0, `-Fc`) | **PASS** | `/www/wwwroot/careid/backups/careid_prod_pre_smartqueue_gemini_20261219_232525.dump` (`6.0M`) |
| SHA-256 checksum | **PASS** | `b60e4c725186966adbe9914d5323255bbee7697ecf2c179f138375fd31a2fb95` |
| Backup TOC integrity (`pg_restore --list`) | **PASS** | `TOC_LINES=1188` |
| Full restore into isolated temp DB | **NOT_TESTED** | Verified via `pg_restore --list` TOC check (zero schema errors); did not create extra DB on production host |

> **Rollback Command (app-only, preserves DB data):**  
> `cd /www/wwwroot/careid/backend && tar -xzf /www/wwwroot/careid/backups/careid_backend_pre_smartqueue_gemini_20261219_232525.tar.gz && pm2 reload careid-backend --update-env`

---

## 3. Additive Migrations Applied

| Migration | Status | Effect |
|---|---|---|
| `20261219200000_add_smartqueue_autonomous_policy` | **PASS** | Added `queue_mode` (default `'MANUAL'`), `priority_policy` on `generated_slots`; `visit_category`, `senior_eligible`, `accessibility_flag`, `displaced_count`, `eta_confidence_minutes` on `appointments` |
| `20261219230000_add_gemini_prediction_lifecycle` | **PASS** | Created `smartqueue_prediction_states` & `smartqueue_prediction_audits` (zero PHI, zero API keys) |

### Production Row Counts (Before = After, Exact Match)

| Table | Before | After | Status |
|---|---|---|---|
| `appointments` | `117` | `117` | **PASS** |
| `generated_slots` | `445` | `445` (`445/445` defaulted to `MANUAL`) | **PASS** |
| `medical_records` | `258` | `258` | **PASS** |
| `device_tokens` | `2` | `2` | **PASS** |
| `queue_audit_events` | `6` | `6` | **PASS** |

---

## 4. Pre-Deployment & Live Production Verification Matrix

| Check | Status | Evidence |
|---|---|---|
| Local `prisma validate` | **PASS** | Schema valid |
| Local Jest (`src/modules/schedule/tests/`) | **PASS** | `6/6` suites, `46/46` tests passed (`13.46s`) |
| Production `prisma generate` & `nest build` | **PASS** | Zero errors |
| PM2 `careid-backend` reload | **PASS** | `status: online`, `pid: 263298`, `unstable restarts: 0` |
| `GET /api/v1/health` | **PASS** | `HTTP 200`, `status: "ok"` |
| Gemini Worker Startup Sweep | **PASS** | Logged `GeminiEvaluationWorker started (workerId=vmi2673411-263298-8705d213, intervalMin=60)`; auto-evaluated all `3` real `COMPLETED` doctor+category scopes (`lease_released=t`, `has_eval_ts=t`) |
| Persisted Audit Records | **PASS** | `3` immutable `EVALUATION_RETAINED_BASELINE` rows in `smartqueue_prediction_audits` |
| `GET /api/v1/queue/prediction-metrics` (auth) | **PASS** | `HTTP 200`, `activeMode: "DETERMINISTIC_BASELINE"`, `lifecycleStatus: "GEMINI_READY_AWAITING_VALIDATION_DATA"`, `workerHealthy: true`, `apiKeyConfigured: true`, `modelConfigured: "gemini-3.5-flash-lite"`, zero secrets exposed |
| Auth Guard (unauthenticated requests) | **PASS** | `/queue/prediction-metrics` → `401`; `/schedules/me/slots` → `401` |
| Socket.IO Polling Handshake | **PASS** | `HTTP 200` on `/socket.io/?EIO=4&transport=polling` |
| Live Mutation Tests (Dynamic ETA booking / real FCM push) | **NOT_TESTED** | Avoided creating synthetic appointments/notifications in live production DB; previously verified on approved window `2026-12-29 15:00–16:00 NY` & local E2E |
| Production Android Apps (`com.careid.doctor` `2011`, `com.example.care_id_doctor_app` `11`) | **PASS (Untouched)** | Not modified, uninstalled, or replaced |

---

## 5. Remaining Limitations / Notes
- **Historical Data:** Production currently has `10` `COMPLETED` appointments with `0` populated `consultation_start_at`/`consultation_end_at` timestamps. The worker keeps `DETERMINISTIC_BASELINE` active automatically until `>= 30` real observed consultations accumulate.
- **No Forced Gemini Activation:** Per safety policy, Gemini was NOT forced active on production without sufficient real historical data and accuracy validation.
