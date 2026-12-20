# CareID — Smart Scheduling Flutter FCM & UI Final QA

**Date:** 2026-12-19  
**Device:** `0025565BN000479` (Doctor App `versionCode=2010`, Patient App `versionCode=10`, both `USE_LOCAL_BACKEND=true`)  
**Production Status:** **HOLD — Not Deployed / Not Modified**

---

## 1. Blocker 1 — Flutter FCM Token Registration Audit

- **Patient App (`CAREID_patient_app/lib/core/services/fcm_service.dart`):** **ALREADY IMPLEMENTED (`PASS` in code)**
  - Uses `FirebaseMessaging.instance.getToken()` and `onTokenRefresh`.
  - Calls `POST /notifications/device-token` with `{ token, platform }` via authenticated `_apiClient` (never sends client `userId`, never logs full token).
  - Revokes via `DELETE /notifications/device-token` on logout.
  - Handles network failures safely without blocking login.
- **Doctor App (`CAREID_doctor_app/lib/core/services/fcm_service.dart`):** **ALREADY IMPLEMENTED (`PASS` in code)**
  - Calls `/notifications/device-token` for register/refresh/revoke via authenticated client.
- **No duplicate notification service or unnecessary rebuild was introduced.**

---

## 2. Blocker 2 — Live FCM Push Delivery on `0025565BN000479`

- **Observed Result:** **BLOCKED**
  - After launching Patient App on `0025565BN000479` (cached session, `adb reverse tcp:3001 tcp:3001` active), `SELECT user_id, platform, is_active, created_at FROM device_tokens` returned **`0` rows**.
  - Because `registerDeviceToken()` runs on fresh login / token refresh rather than warm-resuming a cached session, no active real FCM token was persisted in the local DB yet.
  - Zero pushes were sent to real patients or fabricated.
- **Backend & Worker Status (Already Live-Verified):**
  - `POST/DELETE /api/v1/notifications/device-token` → `200`, survives `docker restart`, revokes cleanly (`is_active=false, revoked_at IS NOT NULL`).
  - `NotificationQueueWorkerService` live tick → `SENT` for due valid, `FAILED / SKIPPED_INVALIDATED_OR_DELETED` for stale/deleted, recovered abandoned 10-min lease → `SENT`.
  - True simultaneous two-worker `FOR UPDATE OF nq SKIP LOCKED` race → `OVERLAPPED_EXECUTION: true`, `EXACTLY_ONE_CLAIMED: true`.
  - Historical `5,174` `QUEUED` rows untouched.

---

## 3. Blocker 3–5 — Doctor/Patient UI & Cross-App Sync

- **Doctor App Navigation:** `AppRoutes.scheduleSlots` (`ScheduleSlotsScreen`) confirmed wired via **`Edit Schedule`** in `doctor_profile_screen.dart:1310-1327`; `LiveQueueScreen` launches from `CONSULTATION_WINDOW` cards.
- **Verified Live Screenshots:** `doc_home.png`, `doc_profile.png`, `doc_sched.png`, `pat_home.png`.
- **Interactive Modal Tap-Through & Live Android Shade Push Display:** **NOT VERIFIED** (requires fresh sign-in on device to trigger `registerDeviceToken()` + interactive modal screenshots).
- **Exact Sync Note:** Backend Socket.IO `/queue` real-time push is **PASS** (verified with live Engine.IO v4 WebSocket clients); Flutter `PatientQueueStatusCard` currently uses manual refresh / load-on-open (polling/refresh button) rather than an active Socket.IO listener.

---

## 4. Final GO / NO-GO Recommendation

- **Backend, Migrations, Concurrency, Socket.IO `/queue`, Persistent `device_tokens`, `SKIP LOCKED` Worker, Fixed-Slot Regression:** **PASS / READY**
- **Overall Unsupervised Production Rollout:** **NO-GO** until:
  1. Fresh sign-in on `0025565BN000479` populates `device_tokens` and confirms live FCM notification-shade display.
  2. Interactive tap-through screenshots are captured for `ScheduleSlotsScreen` / `LiveQueueScreen` and Patient window booking / ETA refresh.
- **Production Remains:** **HOLD** (zero production modifications made).
