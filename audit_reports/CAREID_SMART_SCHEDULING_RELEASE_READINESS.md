# CareID — Smart Scheduling Release Readiness Report

**Date:** 2026-12-19  
**Verdict:** **BACKEND & MIGRATIONS READY (Local Verified) — HOLD Production Rollout Pending Approval**  
**Production Changes Made:** **NONE**

---

## 1. Completed & Verified Checklist

- [x] `20261219180000_add_smart_scheduling_queue` additive migration verified locally (`appointments=119`, `generated_slots=362`, `medical_records=248` preserved)
- [x] `20261219190000_add_device_tokens_and_queue_lease` additive migration verified locally (`device_tokens` + `notification_queues` lease columns; `5,174` historical `QUEUED` rows untouched)
- [x] `FcmService` backed by PostgreSQL `device_tokens` — **verified surviving backend restart**
- [x] `NotificationQueueWorkerService` running live with `FOR UPDATE OF nq SKIP LOCKED`, bounded retries (`3`), stale reminder skip, consent check, and crash-safe lease recovery
- [x] `QueueEngineService` live E2E (`10` tokens `[1..10]`, `11th -> 409`, cancel releases capacity, concurrent race `[201, 409]`, dynamic controls, privacy `ownStatus=200` / `otherBlocked=403`, `32` audit events)
- [x] Real Socket.IO `/queue` WebSocket clients (`Forbidden` unauthorized join blocks, monotonic `queueVersion` `3 -> 4 -> 5`, zero cross-patient PHI)
- [x] Optional Gemini advisory server-side only (`DETERMINISTIC_FALLBACK` verified)
- [x] Fixed-slot regression verified live (`409` overlap guard, `201` create, `200` cancel)
- [x] Backend tests: `queue-engine.service.spec.ts` (`14/14`), `notification-queue-worker.spec.ts` (`5/5`), `appointment-consultation-booking.spec.ts` (`9/9`), `appointment.service.spec.ts` (`18/18`), `tsc --noEmit` (`0`), `nest build` (`0`)
- [x] Doctor Web & Admin Web (`AdminQueueMonitorCard` mounted) builds **PASS**
- [x] Doctor App (`versionCode=2010`) & Patient App (`versionCode=10`) local-API ARM64 APKs installed (`adb install -r`) and launched cleanly on `0025565BN000479`

## 2. Not Verified (Honest Status)
- **Live FCM push display on Android notification shade:** `NOT VERIFIED` (did not send pushes to real users; requires an explicitly authorized test FCM token when ready).
- **Interactive Doctor App `Consultation Window` creation modal screenshot on device:** `NOT VERIFIED` (screen verified through Home/Profile/Clinical Appointments; `ScheduleSlotsScreen` and `LiveQueueScreen` pass `flutter analyze` with `0 issues`).

## 3. Production Deployment Sequence (When Explicitly Approved)
1. Take fresh compressed `pg_dump` backup on `161.97.89.183`.
2. Export `DATABASE_URL` from `/www/wwwroot/careid/backend/.env` before any Prisma command (avoids `prisma.config.ts` fallback to legacy `hvapi_db`).
3. Apply both additive SQL migrations with `psql -v ON_ERROR_STOP=1`:
   - `20261219180000_add_smart_scheduling_queue/migration.sql`
   - `20261219190000_add_device_tokens_and_queue_lease/migration.sql`
4. Mark both applied via `npx prisma migrate resolve --applied`.
5. Run `npx prisma generate`, `npm run build`, and `pm2 restart careid-backend`.
6. Verify `/api/v1/health` HTTP `200`, worker startup log, and existing `notification_queues` untouched.
7. Deploy `doctor_web` and `Admin_web` static builds; build & distribute production-API APKs (`USE_LOCAL_BACKEND=false`) only after backend checks pass.
