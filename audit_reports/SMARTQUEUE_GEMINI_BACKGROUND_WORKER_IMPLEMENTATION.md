# CareID SmartQueue AI — Gemini Background Worker Implementation

**Date:** 2026-12-19  
**Environment:** Local Docker Integration ONLY (`production untouched`)  
**Status:** **IMPLEMENTED & TESTED** (`GEMINI_READY_AWAITING_VALIDATION_DATA`)

## 1. Architectural Gaps Closed
1. **In-memory state replaced by PostgreSQL persistence:** Previously `scopeMode`, evaluation metadata, and rollback history lived only in RAM. Now persisted across restarts and instances in `smartqueue_prediction_states` and `smartqueue_prediction_audits`.
2. **Automatic zero-intervention evaluation worker added:** Previously evaluations required manually calling `POST /prediction-evaluate`. Now `GeminiEvaluationWorkerService` runs automatically on startup catch-up, periodic interval (`SMARTQUEUE_GEMINI_EVALUATION_INTERVAL_MINUTES=60`), and debounced post-consultation completion (`notifyConsultationCompleted`).
3. **Distributed multi-instance safety:** Atomic PostgreSQL lease (`lease_owner`, `lease_expires_at`) with monotonically increasing `evaluation_version` fencing token prevents duplicate evaluations and stale-worker overwrites.

## 2. Files Changed / Added
- `backend/prisma/schema.prisma` — added `SmartQueuePredictionState` & `SmartQueuePredictionAudit` models
- `backend/prisma/migrations/20261219230000_add_gemini_prediction_lifecycle/migration.sql` — additive SQL migration (applied locally)
- `backend/src/modules/schedule/application/use-cases/gemini-evaluation-worker.service.ts` — new distributed-lease background worker
- `backend/src/modules/schedule/tests/gemini-evaluation-worker.service.spec.ts` — unit tests for lease, fencing, cooldown, rollback, debounce, restart recovery
- `backend/src/modules/schedule/application/use-cases/queue-engine.service.ts` — non-blocking `notifyConsultationCompleted` hook after `completeConsultation`
- `backend/src/modules/schedule/schedule.module.ts` — registered & exported `GeminiEvaluationWorkerService`
- `backend/src/modules/schedule/presentation/controllers/queue.controller.ts` — extended `GET /queue/prediction-metrics` and routed `POST /prediction-evaluate` through lease-guarded worker
