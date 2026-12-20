# CareID — AI Smart Scheduling Production Readiness Report

**Date:** 2026-12-19  
**Production Status:** **HOLD — Not Deployed / Not Authorized**

---

## 1. Readiness Gate Checklist

- [x] Additive-only Prisma migration created (`20261219180000_add_smart_scheduling_queue/migration.sql`)
- [x] Zero destructive schema changes; all existing appointments default to `FIXED_SLOT`
- [x] Backend TypeScript compiles cleanly (`npx tsc --noEmit` exit `0`)
- [x] `queue-engine.service.spec.ts` passes (`14/14`, including dynamic 15-min reminders & Gemini fallback)
- [x] `appointment-consultation-booking.spec.ts` passes (`9/9`, isolated `--runInBand`)
- [x] `appointment.service.spec.ts` passes (`18/18`, veterinary `ForbiddenException` expectation fixed)
- [x] Real-time `QueueGateway` (`/queue` namespace) enforces JWT + ownership checks + `queueVersion`
- [x] Dynamic notifications cancel stale pending reminders and respect `appointmentReminders` consent
- [x] `GEMINI_API_KEY` remains strictly server-side with 3s timeout, JSON validation, deterministic fallback, and zero PHI
- [x] Doctor Web (`npm run build`) & Admin Web (`npm run build`) compile cleanly
- [x] Doctor App & Patient App modified Dart files have `0` analysis errors
- [ ] Start local integration Docker backend & PostgreSQL, back up local DB, apply additive migration, and verify live window booking E2E (20 scenarios)
- [ ] Build local-API APKs and perform live E2E screenshot verification on physical Android device `0025565BN000479`
- [ ] Back up production PostgreSQL (`161.97.89.183`) and export `DATABASE_URL` from `.env` before any Prisma command (prevents `prisma.config.ts` fallback to legacy `hvapi_db`)

---

## 2. Deployment & Rollback Plan (When Authorized)

1. Take compressed `pg_dump` backup on `161.97.89.183`.
2. Export `DATABASE_URL` from `/www/wwwroot/careid/backend/.env`.
3. Apply `20261219180000_add_smart_scheduling_queue/migration.sql` with `psql -v ON_ERROR_STOP=1`.
4. Mark applied via `npx prisma migrate resolve --applied 20261219180000_add_smart_scheduling_queue`.
5. Run `npx prisma generate`, `npm run build`, and `pm2 restart careid-backend`.
6. Verify `/api/v1/health` HTTP `200`, existing fixed-slot appointments, and new `/api/v1/queue` endpoints.
7. Rollback: restore previous backend build and restart `careid-backend` (**do NOT drop additive columns**).
