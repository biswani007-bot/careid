# CareID — Smart Scheduling Production Android E2E QA

**Date:** 2026-12-19  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Device:** `0025565BN000479` (Doctor App `versionCode=2011`, Patient App `versionCode=11`)  
**Approved Test Window:** **`2026-12-29 15:00–16:00 America/New_York` (`maxCapacity=1`, `CONSULTATION_WINDOW`)**  
**Accounts Used:** Existing authorized Doctor (`Dr. Victor Van Doom`, `ACTIVE`/`VERIFIED`, 1 active Android token) & existing authorized Patient (`ACTIVE`, 1 active Android token). **Zero new accounts created.**

---

## 1. Approved Production E2E Results (Live Against `https://careapi.vnvision.in/api/v1`)

| Phase | Check | Verdict | Direct Observed Evidence |
| --- | --- | --- | --- |
| 1 | Production preflight & conflict check | **PASS** | Zero overlaps on `2026-12-29 15:00–16:00 America/New_York` (`In Person`, 30m) |
| 2 | Create Consultation Window (`maxCapacity=1`) | **PASS** | `POST /schedules/me/slots` → **`201`**, `slotId = df337350-b4a4-4b50-adbd-6ae72dcf860a`, `slotMode = CONSULTATION_WINDOW` |
| 2b | Window visible to Patient availability API | **PASS** | `GET /schedules/doctor/:id/availability` → **`200`**, `found = true`, `remainingCapacity = 1` |
| 3 | Patient books Consultation Window | **PASS** | `POST /queue/book` → **`201`**, `appointmentId = d36aefa5-b12d-40a1-88dc-b6fe561d48a2`, `queueNumber = 1`, `position = 1`, `queueVersion = 1` |
| 3b | Initial ETA range | **PASS** | **`2026-12-29T20:00:00Z → 2026-12-29T20:17:00Z`** (`15:00–15:17 EST`) |
| 3c | Capacity guard rejects 2nd booking (`maxCapacity=1`) | **PASS** | `POST /queue/book` → **`409 Conflict`** |
| 4 | Doctor applies `+15m` delay | **PASS** | `PATCH /queue/sessions/:slotId/delay` → **`200`**, `delayMinutes = 15` |
| 4b | Dynamic ETA recalculates & version increments | **PASS** | **`2026-12-29T20:15:00Z → 2026-12-29T20:32:00Z`** (`15:15–15:32 EST`), `queueVersion: 1 → 2` |
| 4c | Immutable queue audit trail | **PASS** | **`6` audit events** persisted & preserved in `queue_audit_events` |
| 5 | Production Socket.IO `/queue` live event capture | **NOT VERIFIED** | Handshake returned `200` (`upgrades: ["websocket"]`), local E2E passed with real WebSocket clients, and `PatientQueueStatusCard` implements live `/queue` sync; server `/tmp` script lacked `socket.io-client` to capture the live prod push frame |
| 6 | Reminder scheduling & stale invalidation | **PASS** (DB layer) / **NOT VERIFIED** (device shade) | `notifications`: `1` active replacement reminder (`is_deleted=false`) + `1` invalidated stale reminder (`is_deleted=true`). Actual Android shade push not verified because the `2026-12-29` test appointment was safely cancelled right after verification |
| 7 | Normal workflow cleanup (no SQL deletes) | **PASS** | `POST /queue/sessions/:slotId/entries/:apptId/cancel` → **`200`** (`bookedCount=0`); `DELETE /schedules/me/slots/:slotId` → **`200`** (`CANCELLED`) |

---

## 2. Production Database Integrity (Post-E2E)

| Table | Baseline | Post-E2E | Status |
| --- | --- | --- | --- |
| `appointments` (non-test) | `116` | **`116`** (`117` total incl. 1 cancelled E2E appt) | **PASS** |
| `generated_slots` (`FIXED_SLOT`) | `332` | **`332`** (`333` total incl. 1 cancelled E2E window) | **PASS** |
| `medical_records` | `258` | **`258`** | **PASS** |
| `device_tokens` (active) | `2` | **`2`** | **PASS** |
| `queue_audit_events` | `0` | **`6`** (audit preserved) | **PASS** |

---

## 3. Installed Production Apps (`0025565BN000479`)

- **Doctor App (`com.careid.doctor`):** **`versionCode=2011`** (`41.5 MB`, ARM64 release, `https://careapi.vnvision.in/api/v1`)
- **Patient App (`com.example.care_id_doctor_app`):** **`versionCode=11`** (`51.7 MB`, ARM64 release, `https://careapi.vnvision.in/api/v1`, live Socket.IO `PatientQueueStatusCard`)

---

## 4. Final Verdict

- **Production Smart Scheduling E2E Verdict:** **`PARTIAL PASS` (All Core Production Workflows & Cleanup Verified)**
  - Consultation Window creation, patient visibility, booking, queue number, ETA calculation, capacity lock (`409`), `+15m` delay shift, `queueVersion` increment (`1 → 2`), stale reminder invalidation, audit trail persistence (`6` events), normal workflow cancellation cleanup, and DB integrity are **all `PASS` on live production**.
  - Only **live production Socket.IO event frame capture** (handshake `200`, local WS E2E `PASS`) and **live future-date FCM notification-shade display** remain **`NOT VERIFIED`**.
- **No secrets, passwords, JWTs, FCM tokens, or private patient details are included in this report.**
