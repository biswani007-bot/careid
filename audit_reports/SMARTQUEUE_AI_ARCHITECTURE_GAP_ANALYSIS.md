# SmartQueue AI — Architecture Gap Analysis

**Date:** 2026-12-19  
**Mode:** Evidence-based comparison against target architecture

---

## 1. Architecture Comparison & Decisions

| Component | Target Spec | Actual CareID Implementation | Decision |
| --- | --- | --- | --- |
| Backend | NestJS | NestJS (`D:\careid\backend`, `ScheduleModule`, `NotificationsModule`) | **REUSE** — Zero rewrite |
| Database | PostgreSQL | PostgreSQL 16 (local) / 18 (prod) via Prisma v7.10.1 (`generated_slots`, `appointments`, `queue_audit_events`, `notifications`, `notification_queues`, `device_tokens`) | **REUSE + ADDITIVE MIGRATION** |
| Queue Processing | Redis + BullMQ | PostgreSQL `FOR UPDATE OF nq SKIP LOCKED` worker (`NotificationQueueWorkerService`) with 2-min lease recovery & bounded exponential backoff | **REUSE PostgreSQL WORKER** — Adding Redis + BullMQ would introduce a second broker, duplicate queue state, and extra failure modes with zero benefit over the already-verified atomic PostgreSQL worker. |
| Real-Time | WebSockets | NestJS Socket.IO `/queue` namespace (`QueueGateway`) with JWT auth, room-scoped isolation, monotonic `queueVersion`, and REST reconnect fallback | **REUSE** |
| AI Prediction | Python / FastAPI | Backend-only deterministic ETA engine (`calculateQueueEtas`) + optional server-side Gemini operational advisory (`QueueAdvisoryService`, 3s timeout, strict schema validation, zero PHI) | **NO SEPARATE FASTAPI SERVICE** — Adding a Python microservice solely for duration heuristics would increase latency and operational risk without improving accuracy or safety. Instead, strengthen `QueueAdvisoryService` with structured optimization plans, confidence bounds, and strict deterministic policy validation. |
| Push Notifications | Firebase | Firebase Admin SDK + PostgreSQL `device_tokens` table (`FcmService`) | **REUSE** |
| SMS / WhatsApp | Existing approved providers | `SmsGatewayService` supports console/local test inbox only; no paid WhatsApp provider configured | **DEFER / BLOCKED** — Do not activate paid providers without explicit approval. |
| Frontends | Existing CareID Apps | Flutter Doctor App, Flutter Patient App, React Doctor Web, React Admin Web | **EXTEND IN PLACE** |

---

## 2. Genuine Gaps Selected for Implementation (Minimum-Change Plan)

1. **Additive Prisma Schema (`20261219200000_add_smartqueue_autonomous_policy`):**
   - `GeneratedSlot`:
     - `queueMode` (`String @default("MANUAL")`) — `'MANUAL' | 'AUTONOMOUS'` (existing doctors safely remain `MANUAL`)
     - `priorityPolicy` (`Json?`) — doctor-approved rules (`enableSeniorPriority`, `seniorAgeThreshold`, `enableAccessibilityPriority`, `enableFollowUpOptimization`, `maxStarvationDisplacements`, `categoryDurations`)
   - `Appointment`:
     - `visitCategory` (`String @default("GENERAL")`) — `'GENERAL' | 'FOLLOW_UP' | 'COMPLEX'`
     - `seniorEligible` (`Boolean @default(false)`) — explicit booking flag (never inferred from PHI)
     - `accessibilityFlag` (`Boolean @default(false)`) — explicit accommodation flag
     - `displacedCount` (`Int @default(0)`) — persisted starvation protection counter
     - `etaConfidenceMinutes` (`Int @default(5)`) — explicit ETA uncertainty window
2. **Backend (`queue-engine.service.ts`, `queue-advisory.service.ts`, `queue.dto.ts`, `queue.controller.ts`):**
   - **Fix `addWalkIn` capacity defect:** Enforce `bookedCount < maxCapacity` inside `SELECT ... FOR UPDATE` transaction.
   - **Add `updateQueuePolicy`** (`PATCH /queue/sessions/:slotId/policy`): Configure `MANUAL`/`AUTONOMOUS` mode, approved priority rules, and category durations (audits every policy change).
   - **Implement policy-aware autonomous optimization:** In `AUTONOMOUS` mode, automatically evaluate eligible unlocked entries (respecting doctor priority, approved senior/accessibility rules, follow-up ordering, and persisted `displacedCount` starvation cap), persist every automatic move with reason in `queue_audit_events`. In `MANUAL` mode, calculate ETAs only — never auto-reorder.
   - **Add structured AI optimization preview & validator:** `GET /queue/sessions/:slotId/optimization` (returns validated `QueueOptimizationPlan` with confidence & reasons without mutating DB) + `POST /queue/sessions/:slotId/optimization/apply` (doctor explicitly applies or overrides). Validator strictly rejects invalid IDs, locked-position moves, capacity violations, stale `queueVersion`, or unknown priority overrides.
3. **Doctor App (`live_queue_screen.dart`):**
   - Add `MANUAL` / `AUTONOMOUS` toggle + Priority Policy dialog (senior, accessibility, follow-up, category durations).
   - Add Queue Audit History bottom sheet.
   - Keep existing dashboard, fixed-slot UI, and visual design intact.
4. **Doctor Web (`ScheduleManagementPage.tsx`):**
   - Add concise Consultation Window indicator + `queueMode` / capacity display in existing slots list without redesigning the page.
