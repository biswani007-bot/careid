# CareID — Bug #19: Prescription Reminder Business Logic Audit & Fix

**Date:** 2026-12-16  
**Environment:** Local Integration Only (`careid_integration_db`, `http://localhost:5174`, `http://localhost:3001/api/v1`)  
**Final Status:** **PASS**

---

## 1. Original Bug #19 Description

> **19. Prescription Reminder State Incorrect:** `READY FOR PICKUP` and `Not Collected` records simultaneously display `Reminder State: Suppressed`.

---

## 2. Existing Business-Rule Evidence

Inspection of `backend/src/modules/prescription/prescription-reminder.service.ts` (`PrescriptionReminderService`), `prescription.service.ts`, and `schema.prisma` (`PrescriptionReminderSchedule`) confirms:
- Reminder scheduling is governed by `prescription_reminder_schedules` (`status`: `ACTIVE | PAUSED | CANCELLED | COMPLETED`, `enabled`: `boolean`, `collectedAt`: `DateTime?`) and fallback `[PICKUP_REMINDER]` trailer metadata in `prescriptions.notes`.
- When a prescription is collected (`markCollected`), the schedule is atomically set to `status = 'CANCELLED'`, `enabled = false`, `collectedAt = timestamp`, and pending `SCHEDULED`/`QUEUED` events are cancelled.
- `processDueSchedule` only processes schedules where `status = 'ACTIVE'` and `enabled = true`. Prescriptions without a `prescription_reminder_schedules` row or `[PICKUP_REMINDER]` trailer are never scheduled by the worker.

---

## 3. Database & API Field Meanings (`careid_integration_db`)

Read-only query of all `143` prescriptions in `careid_integration_db`:

| DB `prs.status` | `prs.enabled` | `collected_at IS NOT NULL` | `[PICKUP_REMINDER]` trailer | Count | Authoritative Meaning |
|---|---|---|---|---:|---|
| `NULL` | `NULL` | `false` | `false` / `NULL` | **98** | No reminder schedule/preference configured (`NOT_CONFIGURED`) |
| `CANCELLED` | `false` | `true` | `true` | **21** | Collected; reminders cancelled/suppressed (`SUPPRESSED`) |
| `ACTIVE` | `true` | `false` | `true` / `NULL` | **23** | Uncollected; active reminder cycle (`ACTIVE`) |
| `PAUSED` | `false` | `false` | `true` | **1** | Uncollected; reminders explicitly paused/disabled (`DISABLED`) |

In `PrescriptionResponseDto`:
- `collected`: `true` if `rs.collectedAt || rs.status === 'CANCELLED' || rs.status === 'COMPLETED'` (or trailer `collected === true`), else `false` / `undefined`.
- `pickupReminderEnabled`: `true` when `rs.enabled && !collected && rs.status === 'ACTIVE'`, `false` when disabled/cancelled, `undefined` when unconfigured.
- `reminderStatus` *(added)*: `'ACTIVE' | 'DISABLED' | 'SUPPRESSED' | 'NOT_CONFIGURED'`.

---

## 4. Authoritative Reminder Status Truth Table

| `collected` | `pickupReminderEnabled` | Backend `reminderStatus` | Frontend Pickup Status | Frontend Reminder Label | `remindersSuppressed` |
|---|---|---|---|---|---|
| `false` / `undefined` | `true` | `ACTIVE` | `READY FOR PICKUP` | `Active (N sent)` | `false` |
| `false` / `undefined` | `false` | `DISABLED` | `READY FOR PICKUP` | `Disabled` | `false` |
| `false` / `undefined` | `null` / `undefined` | `NOT_CONFIGURED` | `READY FOR PICKUP` | `Not Configured` | `false` |
| `true` | `true` *(or cancelled)* | `SUPPRESSED` | `COLLECTED` | `Suppressed` | `true` |
| `true` | `false` *(no suppression)* | `DISABLED` *(or `SUPPRESSED` if cancelled)* | `COLLECTED` | `Disabled` / `Suppressed` | `false` / `true` |
| `false` | any *(explicit `reminderStatus='SUPPRESSED'`)* | `SUPPRESSED` | `READY FOR PICKUP` | `Suppressed` | `true` |
| Missing / malformed | Missing / malformed | `NOT_CONFIGURED` | `READY FOR PICKUP` | `Not Configured` | `false` |

---

## 5. Root Cause of Previous Behavior

1. **Original bug (`remindersSuppressed: isCollected || !p.pickupReminderEnabled`):** Treated `pickupReminderEnabled === undefined` (98 unconfigured prescriptions) and `false` (`PAUSED`) as `remindersSuppressed: true` (`"Suppressed — Protected from spam after pickup"`).
2. **Assessment of `remindersSuppressed: isCollected`:** That intermediate fix removed the false `Suppressed` label on uncollected prescriptions, **but** collapsed all non-collected rows (`ACTIVE`, `DISABLED`, and `NOT_CONFIGURED`) into `"Active (0 sent)"` — violating the rule against assuming unconfigured or disabled prescriptions have reminders enabled.

---

## 6. Exact Code Changes

- **Backend DTO:** `D:\careid\backend\src\modules\prescription\dto\prescription.dto.ts` — added optional `reminderStatus?: 'ACTIVE' | 'DISABLED' | 'SUPPRESSED' | 'NOT_CONFIGURED'`.
- **Backend Service:** `D:\careid\backend\src\modules\prescription\prescription.service.ts` — `mapDto` derives `reminderStatus` from `p.reminderSchedule` / `[PICKUP_REMINDER]` trailer without fabricating `pickupReminderEnabled = true` on missing/malformed data.
- **Frontend Service:** `D:\careid\Admin_web\src\services\prescriptionService.ts` — added `reminderStatus` to `Prescription`.
- **Frontend Dashboard:** `D:\careid\Admin_web\src\components\operations\AdminPrescriptionPickupDashboard.tsx` — added exported `resolvePrescriptionReminderState()` pure helper and updated table rendering to distinguish `Suppressed`, `Active (N sent)`, `Disabled`, and `Not Configured`.
- **Backend Tests:** `D:\careid\backend\src\modules\prescription\tests\prescription.service.spec.ts` — added 6 `reminderStatus` regression tests.

---

## 7. Regression Test Results

- **Backend (`D:\careid\backend`):**
  - `npx jest src/modules/prescription/tests/` → **5/5 suites, 84/84 tests passed**
  - `npm run build` (`nest build`) → **PASS (exit code 0)**
- **Frontend Truth-Table Unit Verification (10/10 cases):**
  - `test_bug19_truth_table.mjs` → **ALL 10 FRONTEND REMINDER TRUTH-TABLE ASSERTIONS PASSED**
- **Admin Web (`D:\careid\Admin_web`):**
  - `npm run lint` (`oxlint`) → **0 errors** (412 warnings)
  - `npm run build` (`tsc -b && vite build`) → **PASS (exit code 0)**

---

## 8. Live Browser & API Verification

Rebuilt `backend` and `admin-web` in `D:\careid\docker-compose.integration.yml` and verified `http://localhost:5174/admin/operations/prescriptions`:
- `GET /api/v1/prescriptions` returned `50` items, all with `reminderStatus: "NOT_CONFIGURED"` (matching the 50 newest unconfigured rows in PostgreSQL).
- UI rendered `50` rows: `Suppressed: 0`, `Active: 0`, `Disabled: 0`, `NotConfigured: 50` (`READY FOR PICKUP | — Not Collected — | Not Configured`).
- Search (`Vitamin` → `1` row) and responsive viewports (`1920x1080`, `1280x800`, `393x852` with `hOverflow: false`) verified with **0** console errors and **0** failed requests.

---

## 9. Remaining Ambiguities

- None for `AdminPrescriptionPickupDashboard.tsx`. Existing `prescription-reminder.service.ts` schedules remain the authoritative source for reminder execution.

---

## 10. Final Status

**PASS**
