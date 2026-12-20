# CareID — SmartQueue Capacity Fix QA

**Date:** `2026-12-20`

## Files Modified
- `backend/src/modules/appointment/application/use-cases/appointment.service.ts`: Added `FOR UPDATE` row lock on `generated_slots`; for `CONSULTATION_WINDOW`, skips exclusive `doctorConflict`, enforces `activeWindowBookings < maxCapacity`, assigns `queueNumber`/`currentPosition`, increments `bookedCount`, and keeps `status = 'AVAILABLE'` while `newBookedCount < maxCapacity`. `FIXED_SLOT` logic unchanged.
- `backend/src/modules/schedule/application/use-cases/schedule.service.ts`: Computes authoritative `activeBookingCount` from `appointments` (`isDeleted = false`, `status NOT IN ('CANCELLED', 'NO_SHOW')`) in both `getAvailableSlots` and `listMySlots`; keeps partially-filled `CONSULTATION_WINDOW` slots bookable (`AVAILABLE`).
- `backend/src/modules/schedule/application/use-cases/queue-engine.service.ts`: `getDoctorQueueSession` computes `bookedCount` from active non-cancelled/no-show entries.
- `doctor_web/src/pages/settings/ScheduleManagementPage.tsx`: Added authoritative `bookedCount/maxCapacity booked` readout under the status badge for `CONSULTATION_WINDOW` rows.

## Regression Test Results
- `npx tsc --noEmit` → **PASS** (`0` errors)
- `npx jest src/modules/schedule/tests/ src/modules/appointment/tests/ --runInBand` → **PASS** (`12/12` suites, **`127/127` tests passed**)
- `doctor_web` `tsc -b && vite build` → **PASS** (`8.07s`, `assets/index-BN4q9V1L.js`)
