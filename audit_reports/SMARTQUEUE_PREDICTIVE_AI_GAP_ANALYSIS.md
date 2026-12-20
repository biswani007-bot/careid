# CareID SmartQueue AI — Phase 4 Predictive AI Gap Analysis

**Date:** 2026-12-19  
**Environment Audited:** Local Integration (`careid_integration_db`, `http://localhost:3001/api/v1`)  
**Production Status:** **UNTOUCHED**

---

## 1. Existing SmartQueue Architecture

| Capability | Existing Location | Current State |
|---|---|---|
| Consultation Window & Capacity | `schedule.service.ts`, `generated_slots` | IMPLEMENTED (`FIXED_SLOT` / `CONSULTATION_WINDOW`, `maxCapacity`, atomic locking) |
| Stable Queue Numbers & ETA | `queue-engine.service.ts` (`calculateQueueEtas`) | IMPLEMENTED (deterministic using `DEFAULT_VISIT_DURATION_MINUTES`: `GENERAL=12m`, `FOLLOW_UP=8m`, `COMPLEX=20m`) |
| MANUAL / AUTONOMOUS Policy | `queue-engine.service.ts`, `queue.controller.ts` | IMPLEMENTED (`PATCH /queue/sessions/:slotId/policy`, `GET/POST /optimization`) |
| Priority, Locks, Overrides, Starvation | `queue-advisory.service.ts` | IMPLEMENTED (`validateOptimizationPlan`, `buildOptimizationPlan`, `displacedCount`) |
| Realtime Updates | `queue.gateway.ts` | IMPLEMENTED (Socket.IO `/queue` with JWT auth) |
| Reminder Scheduling | `queue-notification.service.ts` | IMPLEMENTED (`QUEUE_REMINDER:*` + lease worker + stale invalidation) |
| Audit Logging | `queue_audit_logs` | IMPLEMENTED (`WINDOW_BOOKED`, `POLICY_UPDATED`, `AUTONOMOUS_REORDER`, `POSITION_LOCKED`, `WALK_IN_ADDED`, `QUEUE_RECALCULATED`) |

---

## 2. Real Historical Data Audit (`careid_integration_db`)

Direct PostgreSQL audit executed on `2026-12-19`:

| Metric | Observed Value |
|---|---|
| Total appointments | `120` |
| `SCHEDULED` | `93` |
| `CONFIRMED` | `4` |
| `IN_PROGRESS` | `11` |
| `COMPLETED` | `10` |
| `CANCELLED` | `1` |
| `RESCHEDULED` | `1` |
| Appointments with `consultation_start_at` populated | **`0`** |
| Appointments with `consultation_end_at` populated | **`0`** |
| **Valid observed duration samples** (`COMPLETED`, non-deleted, `1 <= min <= 180`) | **`0`** |
| Distinct `visit_category` values in DB | `1` (`GENERAL` only) |

### Key Finding
**There are currently `0` reliable historical consultation duration samples.** Scheduled `duration_minutes` values exist on appointments, but per Phase C requirements they must **not** be treated as actual observed consultation durations.

**Promotion Decision:** **`ML_MODEL_NOT_PROMOTED — INSUFFICIENT_EVIDENCE`**

---

## 3. Identified Gaps to Close in Phase 4

1. **No dedicated predictive duration microservice** (`D:\careid\smartqueue-ai`) exposing explainable duration + confidence intervals with strict zero-PHI contracts.
2. **No chronological model evaluation pipeline** comparing deterministic baselines vs. regression/boosting models with explicit leakage prevention and promotion gates.
3. **No resilient prediction client in NestJS** with short timeout, bounded retry, circuit breaker, SHA-256 pseudonymized `doctorKey`, and instant deterministic fallback.
4. **No explicit `predictionSource` / `modelVersion` / `confidenceRangeMinutes`** surfaced in `QueueSessionResponseDto` or `LiveQueueScreen`.
5. **No timestamp-recording verification notice**: `consultation_start_at` / `consultation_end_at` must be consistently captured during real `start` / `complete` transitions so future ML evaluation has real labeled data.
