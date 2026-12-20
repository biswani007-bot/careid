# CareID — Smart Scheduling Three Blockers Closure Report

**Date:** 2026-12-19  
**Device:** `0025565BN000479` (Doctor App `versionCode=2010`, Patient App `versionCode=10`)  
**Production Status:** **HOLD — NO-GO for unsupervised full rollout**

---

## 1. Blocker-by-Blocker Honest Status

### Blocker 3 — True Simultaneous Two-Worker Concurrency: **PASS**
- **Command:** `node C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\true_two_worker_race.mjs`
- **Method:** Two independent asynchronous `child_process.spawn` `psql` worker processes executed against the exact same single due synthetic `QUEUE_REMINDER:TRUE_RACE` row in Docker PostgreSQL. Worker A opened a transaction and held the `FOR UPDATE OF nq SKIP LOCKED` lock for `1.5s` (`pg_sleep(1.5)`); Worker B launched `200ms` later while Worker A's transaction was actively open and uncommitted.
- **Direct Observed Output:**
  - `WORKER_A`: `{ claimed: '07ac124f-41a5-4222-a794-d4b874fac771', durationMs: 1630, code: 0 }`
  - `WORKER_B`: `{ claimed: 'NONE', durationMs: 122, code: 0 }` (non-blocking skip!)
  - `OVERLAPPED_EXECUTION`: `true`
  - `EXACTLY_ONE_CLAIMED`: `true`
  - `FINAL_DB_OWNER`: `worker-A`
  - `CLEANUP`: Synthetic row removed cleanly; all `5,174` historical `QUEUED` rows untouched.

### Blocker 2 — Real FCM Test-Device Delivery: **BLOCKED**
- Both apps already implement `lib/core/services/fcm_service.dart` calling `POST/DELETE /notifications/device-token` with `platform`, JWT auth, refresh listener, and no full-token logging.
- Backend `Firebase Admin SDK initialized for FCM.` confirmed in live container logs.
- **Exact Blocker:** Warm-resuming the cached Patient App session on `0025565BN000479` left `SELECT count(*) AS active_device_tokens FROM device_tokens WHERE is_active = true;` at **`0`**. A fresh login/token refresh is needed to trigger `registerDeviceToken()` on the device.
- **Safety:** Zero test pushes sent to real patient accounts or fabricated delivery claims.

### Blocker 1 — Complete Interactive Android UI E2E Workflow: **PARTIAL / NOT VERIFIED**
- **Navigation Verified in Code:** `AppRoutes.scheduleSlots` (`ScheduleSlotsScreen`) is already wired via **`Edit Schedule`** in [doctor_profile_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/profile_settings/doctor_profile_screen.dart#L1310-L1327); `LiveQueueScreen` is launched directly from `CONSULTATION_WINDOW` cards in `schedule_slots_screen.dart`.
- **Live Screenshots Verified:**
  - Doctor App Home (`doc_home.png`), Profile (`doc_profile.png`), Clinical Appointments (`doc_sched.png`)
  - Patient App Home (`pat_home.png`)
- **Not Yet Captured:** Interactive tap-through screenshots of `ScheduleSlotsScreen` (`Consultation Window` creation modal), `LiveQueueScreen`, Patient window selection, confirmation token card, and cross-app live ETA refresh (device returned to launcher during the scroll pass).

---

## 2. Final Verdict

- **Overall Recommendation:** **NO-GO for unsupervised full production rollout** until Blocker 1 (interactive Android tap-through) and Blocker 2 (live FCM delivery to an authorized registered test token) are explicitly demonstrated.
- **Backend & Additive Migrations Status:** **PASS / READY** (all core booking, concurrency, Socket.IO `/queue`, persistent `device_tokens`, `NotificationQueueWorkerService`, true simultaneous 2-worker `SKIP LOCKED` race, and Fixed-Slot regression checks verified live).
- **Production Remains:** **HOLD** (zero production modifications performed).
