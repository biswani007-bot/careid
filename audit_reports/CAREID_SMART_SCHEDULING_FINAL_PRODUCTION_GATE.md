# CareID — Smart Scheduling Final Production Gate

**Date:** 2026-12-19  
**Device:** `0025565BN000479` (Doctor App `versionCode=2010`, Patient App `versionCode=10`, both `USE_LOCAL_BACKEND=true`)  
**Production Changes Made:** **NONE**

---

## 1. Final Production Gate Test Matrix

| Gate Area | Test | Verdict | Direct Observed Evidence |
| --- | --- | --- | --- |
| Preflight | Docker stack, `/health` `200`, Firebase Admin SDK init, Worker boot, ADB reverse `3001` | **PASS** | All 5 containers healthy; `Firebase Admin SDK initialized for FCM.`; `NotificationQueueWorker started (worker-1-zru0aa, interval=30000ms).` |
| Additive Migrations | `20261219180000_add_smart_scheduling_queue` & `20261219190000_add_device_tokens_and_queue_lease` | **PASS** | Cleanly applied locally; zero destructive SQL; all existing counts preserved |
| Consultation Window E2E | Create window (`cap=10`), book 10 unique tokens, reject 11th, cancel, concurrent race | **PASS** | `10` tokens `[1..10]`, 11th=`409`, cancel=`bookedCount=9`, concurrent race=`[201, 409]`, `32` audit events |
| Dynamic Queue Controls | Reorder, delay `+15m`, start, complete, Gemini advisory fallback, privacy isolation | **PASS** | All `200`, `advisorySource: DETERMINISTIC_FALLBACK`, `ownStatus=200`, `otherBlocked=403` |
| Socket.IO `/queue` | Real Engine.IO v4 WebSocket clients, room auth, monotonic versions, zero PHI leak | **PASS** | Unauthorized joins rejected (`Forbidden`), `DOCTOR_DELAYED (v3)` → `CONSULTATION_STARTED (v4)` → `CONSULTATION_COMPLETED (v5)`, `hasOtherName: false` |
| `DeviceToken` Persistence | `POST /notifications/device-token` → `docker restart` → DB verify → `DELETE` | **PASS** | `200` → persisted (`is_active=true`) across restart → revoked (`is_active=false, revoked_at IS NOT NULL`) |
| **Live Worker Processing** | Real Docker `NotificationQueueWorkerService` 30s tick on PostgreSQL | **PASS** | `Gate Test Due -> SENT`, `Gate Test Invalidated -> FAILED / SKIPPED_INVALIDATED_OR_DELETED`, `Gate Test Lease (10m stale) -> recovered & SENT` |
| **Historical Queue Safety** | Existing `5,174` `QUEUED` rows untouched | **PASS** | `HISTORICAL_QUEUED_UNTOUCHED: 5174` before & after live worker ticks |
| **Fixed-Slot Regression** | Overlap guard `409`, clean create `201 FIXED_SLOT`, cancel `200` | **PASS** | All `362` pre-existing slots defaulted to `FIXED_SLOT` |
| Builds & Unit Tests | `tsc --noEmit`, `nest build`, `queue-engine` (`14/14`), `notification-queue-worker` (`5/5`), `appointment-consultation-booking` (`9/9`), `appointment.service` (`18/18`), Doctor/Patient `flutter analyze`, Doctor Web & Admin Web builds | **PASS** | All passed with `0` errors |
| Live Device Launch & Screenshots | Doctor App (`doc_home.png`, `doc_profile.png`, `doc_sched.png`) & Patient App (`pat_home.png`) | **PASS** | Installed via `adb install -r` (data preserved), running live against local API |
| **Two-Worker Concurrent Race** | True async `child_process.spawn` `FOR UPDATE OF nq SKIP LOCKED` race | **PASS** | `OVERLAPPED_EXECUTION: true`, `EXACTLY_ONE_CLAIMED: true` (`worker-A`: `1630ms` claimed row, `worker-B`: `122ms` got `NONE`) |
| **Authorized Real-Device FCM Push Display** | Notification shade display on `0025565BN000479` via live FCM | **BLOCKED** | `SELECT count(*) FROM device_tokens WHERE is_active = true` → **`0`** (no active authorized test-device FCM token registered locally) |
| **Interactive Device Window/Queue Tap-Through** | Doctor App `ScheduleSlotsScreen` / `LiveQueueScreen` & Patient App window booking modal screenshots | **NOT VERIFIED** | Route confirmed (`Edit Schedule` in `doctor_profile_screen.dart:1314-1326`); Home/Profile/Clinical Appointments verified live; interactive modal screenshots pending |

---

## 2. Known Limitation (Honest Engineering Note)
- **At-least-once delivery across FCM network timeouts:** Because the DB transaction is intentionally released *before* calling FCM over the network, a hard network timeout after FCM accepts a message could trigger a bounded retry. This is the standard safe tradeoff over holding PostgreSQL row locks across external HTTP calls.

---

## 3. Final Production Readiness Verdict

> **Verdict: CONDITIONAL GO (Backend & Additive Migrations Ready) — NO-GO for Unsupervised Auto-Deploy**
>
> - **Ready for phased production deployment (when explicitly approved):** Both additive migrations, `QueueEngineService`, `QueueGateway`, `QueueAdvisoryService`, PostgreSQL `DeviceToken` storage, `NotificationQueueWorkerService` (with `QUEUE_REMINDER:%` safety scope), `doctor_web`, and `Admin_web`.
> - **Explicitly HOLD:** Production remains untouched until you approve the rollout AND confirm whether you want an interactive staging push test with a dedicated test FCM token first.
