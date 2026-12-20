# SmartQueue AI — Implementation Report

**Date:** 2026-12-19  
**Environment:** Local integration only (`http://localhost:3001/api/v1`). **Production was NOT modified in this pass.**

---

## 1. Summary of Completed Gap Closures

### Additive Database Migration
- `backend/prisma/migrations/20261219200000_add_smartqueue_autonomous_policy/migration.sql`
  - `generated_slots`: `queue_mode` (`DEFAULT 'MANUAL'`), `priority_policy` (`JSONB`).
  - `appointments`: `visit_category` (`DEFAULT 'GENERAL'`), `senior_eligible` (`DEFAULT false`), `accessibility_flag` (`DEFAULT false`), `displaced_count` (`DEFAULT 0`), `eta_confidence_minutes` (`DEFAULT 5`).
  - Applied cleanly to local PostgreSQL (`362/362` existing slots defaulted safely to `MANUAL`).

### Backend Changes (`D:\careid\backend`)
- `src/modules/schedule/presentation/dto/queue.dto.ts`
  - Added `seniorEligible`, `accessibilityFlag` on `BookWindowDto` and `visitCategory`, `seniorEligible`, `accessibilityFlag` on `WalkInQueueDto`.
  - Added `UpdateQueuePolicyDto` (with `@IsObject()` on `categoryDurations`) and `ApplyOptimizationDto` (with `@IsArray() @IsUUID('all', { each: true })` on `orderedAppointmentIds`).
  - Added `queueMode`, `priorityPolicy`, `visitCategory`, `seniorEligible`, `accessibilityFlag`, `etaConfidenceMinutes`, `displacedCount` to response DTOs.
- `src/modules/schedule/application/use-cases/queue-advisory.service.ts`
  - Added `buildOptimizationPlan(...)` (explainable deterministic recommendation with `reasonCode`, `changedCount`, `confidenceMinutes`, and starvation warnings — zero PHI, zero diagnosis).
  - Added `validateOptimizationPlan(...)` (strict guard rejecting stale `queueVersion`, moved locked positions, duplicate/missing/foreign IDs, or exceeding max moves).
- `src/modules/schedule/application/use-cases/queue-engine.service.ts`
  - Enforced `MANUAL` (preserve order, ETA only) vs `AUTONOMOUS` (apply validated policy ordering automatically, persist `displacedCount`, audit every `AUTONOMOUS_REORDER` move).
  - Fixed `addWalkIn` capacity enforcement (`bookedCount >= maxCapacity` → `409 Conflict`).
  - Fixed `addWalkIn` `bookingSource` enum bug (`'WALK_IN'` → `'DIRECT'` with `notes: '[WALK_IN]'`).
  - Fixed `checkInEntry` and `addWalkIn` `AppointmentStatus` enum bug (`'CHECKED_IN'` → `'CONFIRMED'`, preserving `checkedInAt` timestamp & audit action `'CHECKED_IN'`).
  - Added `updateQueuePolicy`, `previewOptimization`, `applyOptimization`.
- `src/modules/schedule/presentation/controllers/queue.controller.ts`
  - Added `PATCH /queue/sessions/:slotId/policy`, `GET /queue/sessions/:slotId/optimization`, `POST /queue/sessions/:slotId/optimization/apply`.
- `src/modules/schedule/tests/queue-engine.service.spec.ts`
  - Expanded to **17 tests** (added policy optimization, locked/starvation protection, stale `queueVersion` rejection, and walk-in capacity rejection).

### Doctor App (`D:\careid\CAREID_doctor_app`)
- `lib/features/appointments/live_queue_screen.dart`
  - Added **SmartQueue AI Policy** bottom sheet (`Manual`/`Autonomous` `SegmentedButton`, Senior-Citizen Priority switch, Accessibility Accommodation switch, Follow-Up Optimization switch).
  - Added **Queue Audit History** bottom sheet (`GET /queue/sessions/:slotId/audit`).
  - Displays current `Mode: MANUAL|AUTONOMOUS` in session header.

### Patient App (`D:\careid\CAREID_patient_app`)
- `lib/features/appointments/presentation/widgets/patient_queue_status_card.dart`
  - Live Socket.IO `/queue` listener with `queueVersion` guard, reconnect REST reload, clean disposal, manual refresh fallback (unchanged, verified `0 issues`).

---

## 2. Three Genuine Bugs Caught & Fixed During Live E2E

1. `addWalkIn` wrote invalid `AppointmentBookingSource` `'WALK_IN'` → fixed to `'DIRECT'` (`notes: '[WALK_IN]'`).
2. `checkInEntry` & `addWalkIn` wrote invalid `AppointmentStatus` `'CHECKED_IN'` → fixed to `'CONFIRMED'` (preserving `checkedInAt`).
3. Missing `class-validator` decorators (`@IsObject()`, `@IsArray()`, `@IsUUID('all', { each: true })`) on `UpdateQueuePolicyDto` & `ApplyOptimizationDto` caused NestJS `whitelist: true` `ValidationPipe` to return `400` instead of validating and returning `409`.
