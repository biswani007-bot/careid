# SmartQueue AI — Requirement Traceability Matrix

**Date:** 2026-12-19  
**Scope:** Complete read-only audit of `D:\careid` (Backend, Doctor App, Patient App, Doctor Web, Admin Web) prior to gap-closure implementation.  
**Production Rule:** Local integration only (`http://localhost:3001/api/v1`). Production remains untouched without explicit authorization.

---

## Status Legend
- `IMPLEMENTED_AND_VERIFIED` — Full path implemented and verified by automated or live E2E tests.
- `IMPLEMENTED_NOT_VERIFIED` — Code exists end-to-end but lacks full live verification.
- `PARTIALLY_IMPLEMENTED` — Some layers exist; missing key fields, policy enforcement, or UI controls.
- `MISSING` — Not implemented yet.
- `DEFECTIVE` — Implemented with a confirmed bug.
- `BLOCKED` — Externally gated (e.g., paid provider/credentials).

---

## 1. Doctor Functionality (Spec 3.1)

| ID | Requirement | Current Implementation | Files / Endpoints | Status | Priority |
| --- | --- | --- | --- | --- | --- |
| D-01 | Create consultation availability windows | Implemented in Backend, Doctor App, Doctor Web | `schedule.service.ts`, `schedule_slots_screen.dart`, `ScheduleManagementPage.tsx`, `POST /schedules/me/slots` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| D-02 | Configure start and end times | Implemented with working-hour & break validation | `create-schedule.dto.ts`, `schedule.service.ts` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| D-03 | Set maximum patient capacity (1–100) | Enforced atomically with `SELECT ... FOR UPDATE` | `schedule.service.ts`, `queue-engine.service.ts` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| D-04 | Configure consultation categories | `BookWindowDto.visitCategory` exists (`GENERAL`/`FOLLOW_UP`/`COMPLEX`), not persisted on `Appointment` or configurable per window | `queue.dto.ts`, `schema.prisma` | `PARTIALLY_IMPLEMENTED` | P1 |
| D-05 | Configure consultation durations | Hardcoded defaults (`12`/`8`/`20` min), not configurable per consultation window | `queue-engine.service.ts` | `PARTIALLY_IMPLEMENTED` | P1 |
| D-06 | Enable/disable autonomous AI queue mode | Not present on `GeneratedSlot` or UI (must default to `MANUAL` for existing doctors) | `schema.prisma`, `queue.controller.ts` | `MISSING` | P0 |
| D-07 | Configure doctor-approved priority rules | Only binary `ROUTINE`/`DOCTOR_PRIORITY` exists; no configurable senior-citizen, accessibility, or follow-up policy JSON | `queue-engine.service.ts` | `MISSING` | P0 |
| D-08 | Add walk-in patients (within capacity) | `POST /queue/sessions/:slotId/walk-in` exists, **but does not enforce `bookedCount < maxCapacity`** | `queue-engine.service.ts` | `DEFECTIVE` | P0 |
| D-09 | Manually reorder patients | Implemented, locks entry automatically, logs audit event | `PATCH /queue/sessions/:slotId/entries/:id/reorder` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| D-10 | Lock / unlock queue positions | Implemented; locked entries never auto-move | `PATCH /queue/sessions/:slotId/entries/:id/lock` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| D-11 | Override AI recommendations | No structured recommendation preview/override endpoint yet | `queue-advisory.service.ts` | `MISSING` | P1 |
| D-12 | Start & complete consultations | Implemented + Socket.IO broadcast + ETA recalc | `POST .../start`, `POST .../complete` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| D-13 | Delay consultations | Implemented (`0–180` min) + ETA recalc + reminder invalidation | `PATCH /queue/sessions/:slotId/delay` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| D-14 | View live queue progress | Implemented in Doctor App `LiveQueueScreen` | `live_queue_screen.dart`, `GET /queue/sessions/:slotId` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| D-15 | View queue audit history | Backend API + Admin Web exist; Doctor App `LiveQueueScreen` missing audit modal | `GET /queue/sessions/:slotId/audit` | `PARTIALLY_IMPLEMENTED` | P1 |
| D-16 | Preserve Fixed Slot scheduling | Default `FIXED_SLOT` preserved everywhere | `schedule.service.ts`, `generated_slots` | `IMPLEMENTED_AND_VERIFIED` | P0 |

## 2. Patient Functionality (Spec 3.2)

| ID | Requirement | Current Implementation | Files / Endpoints | Status | Priority |
| --- | --- | --- | --- | --- | --- |
| P-01 | Search and select doctor | Existing CareID doctor search | `CAREID_patient_app` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| P-02 | View available Consultation Windows | `AvailableSlot` displays `start–end` and `remainingCapacity` | `book_appointment_date_time_page.dart` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| P-03 | Book without exact time | `POST /queue/book` assigns queue token atomically | `queue-engine.service.ts` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| P-04 | Stable queue number | `queueNumber = max + 1`, never renumbered on reorder/cancel | `queue-engine.service.ts` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| P-05 | Estimated consultation time range + uncertainty | `[etaStartUtc, etaEndUtc]` + disclaimer shown; explicit `confidenceMinutes` not yet persisted | `queue-engine.service.ts`, `patient_queue_status_card.dart` | `PARTIALLY_IMPLEMENTED` | P1 |
| P-06 | Live queue progress & automatic ETA updates | Backend Socket.IO `/queue` + Patient App `PatientQueueStatusCard` Socket.IO listener with `queueVersion` guard | `queue.gateway.ts`, `patient_queue_status_card.dart` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| P-07 | 15-min reminder before estimated turn | `QueueNotificationService` + `NotificationQueueWorkerService` (`FOR UPDATE OF nq SKIP LOCKED`) | `queue-notification.service.ts`, `notification-queue-worker.service.ts` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| P-08 | Reconnect recovery & persistence after reopen | Reconnect calls REST `/status`; `queueVersion` prevents stale overwrites | `patient_queue_status_card.dart` | `IMPLEMENTED_AND_VERIFIED` | P0 |
| P-09 | Privacy / identity isolation (`SELF`/`FAMILY_MEMBER`/`PET`) | Strict ownership checks, no other patient PHI exposed | `queue-engine.service.ts`, `queue.gateway.ts` | `IMPLEMENTED_AND_VERIFIED` | P0 |

## 3. Autonomous AI Queue Management (Spec 3.3)

| ID | Requirement | Current Implementation | Status | Priority |
| --- | --- | --- | --- | --- |
| AI-01 | `MANUAL` vs `AUTONOMOUS` explicit mode (default `MANUAL`) | Missing on `GeneratedSlot` | `MISSING` | P0 |
| AI-02 | Senior-citizen & accessibility approved policies | Not configurable or persisted | `MISSING` | P0 |
| AI-03 | Persisted starvation counter (`displacedCount`) | In-memory parameter only in `calculateQueueEtas`, not persisted on `Appointment` | `PARTIALLY_IMPLEMENTED` | P1 |
| AI-04 | Structured AI optimization plan + validation guard | `QueueAdvisoryService` returns text summary only | `PARTIALLY_IMPLEMENTED` | P0 |
| AI-05 | Deterministic fallback when AI unavailable/invalid/times out | Verified (3s timeout, JSON check, deterministic fallback) | `IMPLEMENTED_AND_VERIFIED` | P0 |
| AI-06 | No clinical diagnosis / no PHI sent to external AI | Strictly non-PHI aggregate metrics only | `IMPLEMENTED_AND_VERIFIED` | P0 |
| AI-07 | SMS & WhatsApp channels | `SmsGatewayService` is console/test-inbox only; WhatsApp not configured | `BLOCKED` | P2 |
