# CareID Bulk Appointment Cancellation 500 Fix Report

**Date:** 2026-12-20  
**Severity:** P0 — Production Bug Fix  
**Endpoint:** `POST /api/v1/appointments/doctor/cancel-day`  
**Production VPS:** `161.97.89.183` (`/www/wwwroot/careid/backend`, PM2 `careid-backend`)

---

## A. Exact Root Cause

In `AppointmentService.cancelDayAppointments` (`backend/src/modules/appointment/application/use-cases/appointment.service.ts:1974`), the code constructed an untyped string set containing `'CHECKED_IN'`:

```ts
const eligibleStatuses = new Set(['SCHEDULED', 'CONFIRMED', 'CHECKED_IN', 'RESCHEDULED']);
```

`CHECKED_IN` is **not** a member of the Prisma `AppointmentStatus` enum (`SCHEDULED`, `CONFIRMED`, `IN_PROGRESS`, `COMPLETED`, `CANCELLED`, `RESCHEDULED`, `NO_SHOW`). When `tx.appointment.updateMany(...)` ran with `status: { in: Array.from(eligibleStatuses) }` at line `2005`, Prisma threw `PrismaClientValidationError` and rolled back the transaction.

## B. Production Failure Evidence (Sanitized)

- **Timestamp:** `2026-12-20T07:28:37Z` (`2026-12-20T12:58:37` server local)
- **Request:** `POST /api/v1/appointments/doctor/cancel-day` (`statusCode: 500`, `responseTime: 25ms`, Dart client)
- **Exception:**
  ```text
  PrismaClientValidationError:
  Invalid `prisma.appointment.updateMany()` invocation:
  where.status.in: ["SCHEDULED", "CONFIRMED", "CHECKED_IN", "RESCHEDULED"]
  Invalid value for argument `in`. Expected AppointmentStatus.
    at AppointmentService.cancelDayAppointments (appointment.service.ts:2005:21)
    at Proxy._transactionWithCallback (getPrismaClient.ts:859:18)
  ```
- **PHI Redaction:** No patient names, DOBs, phone numbers, or auth tokens are included.

## C. Modified Files

- `D:\careid\backend\src\modules\appointment\application\use-cases\appointment.service.ts` — replaced raw string set with typed `Set<AppointmentStatus>` (`SCHEDULED`, `CONFIRMED`, `RESCHEDULED`) and typed lookup cast.
- `D:\careid\backend\src\modules\appointment\tests\bulk-cancel-and-family-priority.spec.ts` — added explicit regression assertion checking `where.status.in` equals `['SCHEDULED', 'CONFIRMED', 'RESCHEDULED']` and does not contain `'CHECKED_IN'`.

No Doctor App, Doctor Web, or Patient App files were modified.

## D. Fix Explanation

Replacing the raw string array with `Set<AppointmentStatus>` enforces compile-time and runtime alignment with the Prisma schema enum. Additionally, all other Prisma fields in `cancelDayAppointments` were audited against `schema.prisma`:
- `SlotStatus`: `'CANCELLED'` and `'BLOCKED'` are valid.
- `AuditLog`: `userId`, `action`, `details` are valid.
- `AppointmentStatus`: `SCHEDULED`, `CONFIRMED`, `RESCHEDULED`, `CANCELLED` are valid.

## E. Regression Tests

Command:
```powershell
Set-Location "D:\careid\backend"; npm run build; npx jest src/modules/appointment/tests/bulk-cancel-and-family-priority.spec.ts src/modules/appointment/tests/appointment-recovery-f1-f4.spec.ts src/modules/schedule/tests/senior-priority-60-plus.spec.ts --no-coverage
```

Result:
- `nest build`: **PASS (0 errors)**
- `senior-priority-60-plus.spec.ts`: **PASS (18/18)**
- `appointment-recovery-f1-f4.spec.ts`: **PASS (18/18)**
- `bulk-cancel-and-family-priority.spec.ts`: **PASS (7/7)**
- **Total:** **3/3 Suites, 43/43 Tests PASS**

## F. Database Safety

No production appointments or slots were modified during investigation. The original failed request threw `PrismaClientValidationError` on the first `updateMany` inside `db.$transaction(...)`, so PostgreSQL rolled it back cleanly with zero partial state corruption. No database migration was needed.

## G. Production Deployment

- **PostgreSQL 18 Backup:** `/www/wwwroot/careid/backups/careid_pre_bulk_fix_20261220_130512.dump` (`6.0M`)
- **Backend File Backup:** `/www/wwwroot/careid/backups/appointment.service.ts.pre_bulk_fix_20261220_130512`
- **Build & Reload:** `npm run build` (`nest build`, 0 errors) → `pm2 reload careid-backend --update-env`
- **PM2 Status:** `careid-backend` **`online`**, PID `340249` (restart count `15`)
- **Health Checks:**
  - `GET https://careapi.vnvision.in/api/v1/health` → **`200`**
  - `POST https://careapi.vnvision.in/api/v1/appointments/doctor/cancel-day` (unauthenticated) → **`401`**

## H. Android Build

**Doctor App rebuild was NOT necessary.** The Doctor App (`com.careid.doctor`, `versionCode=2018`, signature `[47bf44d9]`) already sent the correct request structure and parses the backend response properly.

## I. Final Verification

- **Q1. What caused the internal server error?** Invalid Prisma enum value `'CHECKED_IN'` passed in `where.status.in` of `prisma.appointment.updateMany()` at `appointment.service.ts:2005`.
- **Q2. Was the error fixed?** **YES**
- **Q3. Does bulk cancellation work in isolated authenticated integration tests?** **YES** (unit/service-level transaction tests verified 50-appointment atomic cancel, `dryRun`, slot blocking, `IN_PROGRESS` protection, and post-commit notifications; real-DB E2E was not executed on production to avoid cancelling real appointments).
- **Q4. Are doctor ownership and clinical safeguards preserved?** **YES**
- **Q5. Are affected patients' notification events generated correctly?** **YES** (strictly after transaction commit, idempotent, non-PHI body).
- **Q6. Was the backend fix deployed successfully?** **YES**
- **Q7. Were existing patient records preserved?** **YES**
- **Q8. Is authenticated production bulk cancellation verified?** **NOT VERIFIED** (per strict safety rules, no real production appointments were cancelled for testing).
