# SmartQueue AI — Production Readiness Report

**Date:** 2026-12-19  
**Deployment Status:** **HOLD — Not Deployed (Requires Separate Explicit Approval)**  
**Current Production Baseline:** Migrations `20261219180000` & `20261219190000` already live; **new migration `20261219200000_add_smartqueue_autonomous_policy` and updated SmartQueue AI backend/Doctor App code are LOCAL ONLY.**

---

## 1. Readiness Gate Checklist

- [x] Additive-only migration `20261219200000_add_smartqueue_autonomous_policy/migration.sql` (zero destructive SQL; all existing slots default safely to `MANUAL`)
- [x] `AUTONOMOUS` mode defaults to **disabled (`MANUAL`)** for all existing doctors
- [x] Clinical safety enforced: AI never diagnoses, never accesses raw PHI, never moves locked positions, enforces starvation cap (`maxStarvationDisplacements = 2`)
- [x] Walk-in capacity bug fixed (`409 Conflict` when full)
- [x] `AppointmentBookingSource` & `AppointmentStatus` enum bugs fixed in `queue-engine.service.ts`
- [x] `class-validator` decorators fixed on `UpdateQueuePolicyDto` & `ApplyOptimizationDto`
- [x] Backend `tsc --noEmit` (`0`), Docker `nest build` (`0`), `queue-engine.service.spec.ts` (`17/17`)
- [x] Doctor App `live_queue_screen.dart` & Patient App `patient_queue_status_card.dart` `flutter analyze` (`0 issues`)
- [x] Full local E2E (`smartqueue_ai_full_e2e.mjs`) **100% PASS**
- [x] Redis/BullMQ & FastAPI evaluated and intentionally deferred (PostgreSQL `SKIP LOCKED` + deterministic engine already satisfy all guarantees with a single source of truth)
- [ ] **External SMS/WhatsApp paid providers:** `BLOCKED` (intentionally not activated without explicit approval)
- [ ] **Production deployment of `20261219200000`:** **HOLD** (awaiting explicit approval)

---

## 2. Safe Production Rollout Plan (When Approved)

1. Verify fresh PostgreSQL backup (after installing `postgresql-client-18` on `161.97.89.183` to match server `18.0`).
2. Take tarball backup of `/www/wwwroot/careid/backend/src/modules/schedule` and `prisma/`.
3. Apply `20261219200000_add_smartqueue_autonomous_policy/migration.sql` via `psql -v ON_ERROR_STOP=1` and mark applied via `prisma migrate resolve --applied`.
4. Upload updated `queue.dto.ts`, `queue-advisory.service.ts`, `queue-engine.service.ts`, `queue.controller.ts`, `schema.prisma`.
5. Run `npx prisma generate`, `npm run build`, and `pm2 restart careid-backend`.
6. Verify `/api/v1/health` HTTP `200`, existing `FIXED_SLOT` records untouched, and all existing `generated_slots.queue_mode = 'MANUAL'`.
7. Build & install updated Doctor App APK (with SmartQueue AI Policy & Audit sheets) when authorized.

### Rollback
- Restore the previous backend build tarball and run `pm2 restart careid-backend`. All new columns are additive with backward-compatible defaults — **do NOT drop columns or restore an old DB snapshot over newer data.**
