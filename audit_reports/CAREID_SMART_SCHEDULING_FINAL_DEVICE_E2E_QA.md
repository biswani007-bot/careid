# CareID — Smart Scheduling Final Device & Notification QA

**Date:** 2026-12-19  
**Device:** `0025565BN000479` (1080×2392, USB reverse `tcp:3001 -> tcp:3001`)  
**Installed Versions:**
- Doctor App (`com.careid.doctor`): **`versionCode=2010`** (`41.5 MB`, ARM64 release, `USE_LOCAL_BACKEND=true`)
- Patient App (`com.example.care_id_doctor_app`): **`versionCode=10`** (`51.7 MB`, ARM64 release, `USE_LOCAL_BACKEND=true`)
- Production Status: **HOLD — Not Deployed / Not Modified**

---

## 1. Phase-by-Phase Honest Verdict

| Phase | Check | Verdict | Evidence |
| --- | --- | --- | --- |
| 1 | Preflight (Docker, DB, API, Web, Socket.IO, ADB reverse, device idle) | **PASS** | All 5 containers healthy, `/health` `200`, Web `200`, `UsbFfs tcp:3001 tcp:3001`, phone idle on `com.nothing.launcher` |
| 2 | Doctor App live device launch & navigation | **PASS** (Home / Profile / Schedule verified) | `doc_home.png` (`Dr. Victor Van Doom`, Orthopedics), `doc_profile.png` (`Today's Patients: 2`, `Completed: 2`, `Pending: 1`), `doc_sched.png` (`Upcoming: 1`, `Completed: 2`, `Cancelled: 0`) |
| 2b | Doctor App `ScheduleSlotsScreen` / `LiveQueueScreen` code & analyze | **PASS** (`flutter analyze`: `0 issues`) | Interactive modal screenshot for `Consultation Window` creation **NOT VERIFIED** (no direct button shortcut on `Clinical Appointments` screen without navigating through profile settings route) |
| 3 | Patient App live device launch | **PASS** | `pat_home.png` (`Biswaswagat Pradhan`, `DIGITAL HEALTH ID`, `B+`) |
| 4 | Live Consultation-Window API E2E + Concurrency + Privacy | **PASS** | `10` unique queue tokens `[1..10]`, 11th=`409`, cancel=`bookedCount=9`, concurrent race=`[201, 409]`, dynamic controls all `200`, `advisorySource: DETERMINISTIC_FALLBACK`, privacy `ownStatus=200` / `otherBlocked=403`, `32` audit events |
| 5 | Real Socket.IO `/queue` WebSocket clients | **PASS** | Doctor joined `queue:<slotId>`, Patient 1 joined `appointment:<a1>`, unauthorized joins blocked (`Forbidden`), events `DOCTOR_DELAYED (v3)` → `CONSULTATION_STARTED (v4)` → `CONSULTATION_COMPLETED (v5)` monotonic, zero cross-patient PHI |
| 6 | **15-min Dynamic Notification DB Persistence & Stale Invalidation** | **PASS** | `NOTIFICATIONS_DB`: `activeReminders: 2`, `invalidatedStaleReminders: 5`, `queueRows: 2` (`status: 'QUEUED'` in `notification_queues`) |
| 7 | **Background Worker Consuming `notification_queues`** | **BLOCKED / NOT IMPLEMENTED** | Codebase audit across `backend/src/` found **0** active `@Cron` / worker pollers consuming `notification_queues` |
| 8 | **Persistent FCM Device Token & Live Push Delivery** | **NOT VERIFIED** | `FcmService` (`fcm.service.ts:20-28`) stores device tokens in an **in-memory `Map<string, Set<string>>`** (`DeviceToken` Prisma table migration pending separate approval) — tokens do not persist across backend restarts; no live push sent to real devices |
| 9 | Fixed-Slot Regression | **PASS** | Overlap guard `409`, clean `FIXED_SLOT` create `201` + cancel `200`, all `362` existing slots defaulted to `FIXED_SLOT` |
| 10 | Builds, Analyze & Backend Unit Tests | **PASS** | `tsc --noEmit` `0` errors, `nest build` `0` errors, `queue-engine.service.spec.ts` `14/14`, `appointment-consultation-booking.spec.ts` `9/9`, `appointment.service.spec.ts` `18/18`, Doctor & Patient `flutter analyze` `0` errors, Doctor Web & Admin Web builds `PASS` |

---

## 2. Captured Device Screenshots (Staging Path)

- `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\doc_home.png` (Doctor App Home — `Dr. Victor Van Doom`)
- `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\doc_profile.png` (Doctor App Profile)
- `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\doc_sched.png` (Doctor App Clinical Appointments)
- `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\pat_home.png` (Patient App Home — `Biswaswagat Pradhan`)

*(No credentials, Firebase keys, or device tokens are included.)*

---

## 3. Real Bugs Caught & Fixed During Local E2E

1. `queue-engine.service.ts` & `queue.gateway.ts`: removed nonexistent `isDeleted: false` filter on `PatientProfile`.
2. `schedule.module.ts`: added `JwtModule.register({})` so `QueueGateway` authenticates `/queue` WebSocket clients.
3. `queue-notification.service.ts`: aligned all field/enum names with the real `notifications` and `notification_queues` Prisma schema (`recipientUserId`, `message`, `notificationType: 'PATIENT'`, `JSON.stringify(metadata)`, soft-delete invalidation `isDeleted: true`, `status: 'QUEUED'`).
