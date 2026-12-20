# CareID — SmartQueue Consultation Window Capacity Root Cause

**Date:** `2026-12-20`  
**Affected Production Window:** `9a489d95-04cb-4dbf-9d1d-6929819a52dd` (`2026-12-21`, `10:00–12:00`, `CONSULTATION_WINDOW`, `max_capacity=10`)  
**Affected Linked Appointment:** `ad7dd2cd-7e21-43d9-9033-d4cefba031ff` (`status=SCHEDULED`, `booking_source=DIRECT`)

## Confirmed Root Cause (Database + Source Evidence)
1. **Before fix (production PostgreSQL):**
   - `generated_slots.status = 'BOOKED'` (incorrect — treated multi-patient window as exclusive `FIXED_SLOT`).
   - `generated_slots.booked_count = 0` (never incremented on booking).
   - `appointments.queue_number = NULL`, `current_position = NULL`.
2. **Code defects:**
   - `backend/src/modules/appointment/application/use-cases/appointment.service.ts` booked `CONSULTATION_WINDOW` slots through the legacy `FIXED_SLOT` path: rejecting overlapping doctor bookings, unconditionally setting `status = 'BOOKED'`, leaving `booked_count = 0`, and leaving `queue_number = NULL`.
   - `backend/src/modules/schedule/application/use-cases/schedule.service.ts` dropped windows when `slot.status !== 'AVAILABLE'` and relied on stale `slot.bookedCount`.
   - `backend/src/modules/schedule/application/use-cases/queue-engine.service.ts` read stale `slot.bookedCount` in `getDoctorQueueSession`.
