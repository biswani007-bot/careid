# CareID — AI Smart Scheduling & Dynamic Queue Management Architecture

**Date:** 2026-12-19  
**Stage:** Stage A — Existing System Audit & Integration Architecture  
**Mode:** **READ-ONLY AUDIT — No application code, database schema, or production data modified**

---

## 1. Existing CareID Appointment Infrastructure Audit

### Backend (`D:\careid\backend`)
- **Scheduling Module (`src/modules/schedule`):**
  - `Schedule` (`prisma/schema.prisma:1958`), `ScheduleException` (`2023`), `HolidayCalendar` (`2054`), `Shift` (`2068`), `ShiftAssignment` (`2086`), `GeneratedSlot` (`2101`), `ScheduleAuditLog` (`2129`).
  - `DoctorScheduleSlot` (`1080`) exists as a legacy simple slot table.
  - `ScheduleController` (`/api/v1/schedules`) provides schedule CRUD, `GET /doctor/:doctorProfileId/availability`, `POST /me/slots`, `GET /me/slots`, leave blocks, and statistics.
  - `SlotEngineService` (`src/modules/schedule/application/use-cases/slot-engine.service.ts`) generates fixed slots from recurring working hours and breaks.
- **Appointment Module (`src/modules/appointment`):**
  - `Appointment` (`prisma/schema.prisma:2142`) stores `patientProfileId`, `familyMemberId`, `petId`, `recipientType` (`SELF` / `FAMILY_MEMBER` / `PET`), `doctorProfileId`, `facilityId`, `scheduleId`, `slotId`, `consultationServiceId`, `appointmentDate`, `startTime`, `endTime`, `durationMinutes`, `timezone`, `status` (`AppointmentStatus`), `bookingSource`, `reason`, `notes`.
  - Existing regression suites: `appointment-consultation-booking.spec.ts`, `appointment-hold-durability.spec.ts`, `appointment-recovery-f1-f4.spec.ts`, `appointment-stages-11-16.spec.ts`, `appointment.controller.spec.ts`, `appointment.service.spec.ts`.
- **Notifications (`src/modules/notifications`):**
  - `NotificationTemplate` (`2792`), `Notification` (`2810`), `NotificationPreference` (`2839`), `NotificationQueue` (`2853`), `NotificationAuditLog` (`2870`).
- **Real-Time Infrastructure:**
  - `src/modules/messaging/chat.gateway.ts` uses NestJS `@WebSocketGateway` / Socket.IO. Reuse this pattern (or a dedicated `/queue` namespace on the existing Socket.IO server) with polling fallback. No Redis/BullMQ required.
- **Existing Gemini Integration:**
  - `src/modules/ocr/infrastructure/clients/gemini-ocr.client.ts` already uses `GEMINI_API_KEY` securely on the backend. Reuse the same environment-based configuration for optional advisory scheduling insights.

### Client Applications
- **Doctor App (`D:\careid\CAREID_doctor_app`):** `features/appointments`, `features/dashboard` (`Live Queue` section on `DoctorDashboardScreen`), `features/veterinary`.
- **Patient App (`D:\careid\CAREID_patient_app`):** `features/appointments`, `features/family`, `features/pet`, `features/notifications`.
- **Doctor Web (`D:\careid\doctor_web`) & Admin Web (`D:\careid\Admin_web`):** Existing appointment and schedule management pages.

---

## 2. Reused Components (Zero Unnecessary Duplication)

- Reuse **`GeneratedSlot`** and **`Schedule`** for consultation windows (adding additive columns rather than replacing tables).
- Reuse **`Appointment`** for window bookings (keeping `slotId`, `scheduleId`, `familyMemberId`, `petId`, `recipientType` isolation intact).
- Reuse **`ScheduleAuditLog`** pattern for queue audit events.
- Reuse **`NotificationQueue`** / **`Notification`** for 15-minute dynamic reminders and ETA change alerts.
- Reuse **`Socket.IO` gateway pattern** from `chat.gateway.ts` for live queue updates with HTTP polling fallback.
- Reuse **`GEMINI_API_KEY` backend-only config** from `gemini-ocr.client.ts` with strict timeout + deterministic fallback.

---

## 3. Additive Database Schema Plan (Stage B — Backward Compatible)

> **No destructive changes. All existing fixed-slot records default to `FIXED_SLOT`.**

### Extend `GeneratedSlot` (`generated_slots`)
```prisma
slotMode        String  @default("FIXED_SLOT") @map("slot_mode") // 'FIXED_SLOT' | 'CONSULTATION_WINDOW'
maxCapacity     Int     @default(1) @map("max_capacity")
bookedCount     Int     @default(0) @map("booked_count")
delayMinutes    Int     @default(0) @map("delay_minutes")
queueStatus     String  @default("NOT_STARTED") @map("queue_status") // 'NOT_STARTED' | 'ACTIVE' | 'PAUSED' | 'COMPLETED'
```

### Extend `Appointment` (`appointments`)
```prisma
queueNumber        Int?      @map("queue_number")
currentPosition    Int?      @map("current_position")
isPositionLocked   Boolean   @default(false) @map("is_position_locked")
priorityLevel      String    @default("ROUTINE") @map("priority_level") // 'ROUTINE' | 'DOCTOR_PRIORITY'
etaStartUtc        DateTime? @map("eta_start_utc")
etaEndUtc          DateTime? @map("eta_end_utc")
checkedInAt        DateTime? @map("checked_in_at")
consultationStartAt DateTime? @map("consultation_start_at")
consultationEndAt   DateTime? @map("consultation_end_at")
queueVersion       Int       @default(0) @map("queue_version")
```

### New Supporting Table: `queue_audit_events`
Stores immutable audit records for every booking, cancellation, check-in, start/pause/complete, manual reorder, lock/unlock, walk-in admission, delay update, and automatic recalculation (`id`, `slotId`, `appointmentId?`, `action`, `performedBy?`, `previousPosition?`, `newPosition?`, `reason?`, `metadata?`, `createdAt`).

---

## 4. Deterministic Queue & Dynamic ETA Algorithm (Stage C)

1. **Booking Transaction (`SELECT ... FOR UPDATE` on `generated_slots` row):**
   - Lock target `GeneratedSlot`.
   - Verify `slotMode === 'CONSULTATION_WINDOW'` and `status === 'AVAILABLE'`.
   - Verify `bookedCount < maxCapacity` (reject 11th booking on capacity 10; idempotent retry by client idempotency key).
   - Assign stable `queueNumber = max(queue_number) + 1` (never renumbered for existing patients).
   - Increment `bookedCount`, calculate initial `currentPosition` and `[etaStartUtc, etaEndUtc]`, commit atomically.
2. **Dynamic ETA Calculation (AI-Independent):**
   - Base duration defaults: `GENERAL: 12 min`, `FOLLOW_UP: 8 min`, `COMPLEX: 20 min` (configurable per service/category).
   - For each active waiting entry ordered by locked positions → approved `DOCTOR_PRIORITY` (with starvation cap) → waiting order:
     - `cursor = max(now, windowStart, activeConsultationRemainingEnd) + doctorDelayMinutes`
     - Skip overlapping break intervals.
     - `etaStart = cursor`, `etaEnd = cursor + predictedDuration + varianceBuffer (e.g., 5–10 min)`.
     - Flag `extendsBeyondWindow = etaEnd > windowEnd`.
3. **Concurrency & Fairness:**
   - Every queue mutation runs inside a Prisma `$transaction` locking the `generated_slots` row and increments `queueVersion` so stale WebSocket/polling events never overwrite newer state.
   - Automatic recalculation never moves `isPositionLocked === true` entries.
4. **Optional Gemini Advisory Layer (Stage E):**
   - Backend-only, bounded timeout (e.g., 3s), strict JSON schema validation.
   - Permitted: de-identified duration-pattern insights & delay explanations.
   - Forbidden: clinical diagnosis, urgency inference, modifying queue positions directly, accessing PHI, blocking booking availability.

---

## 5. Staged Implementation Order

1. **Stage A (Completed):** Audit & architecture plan (this document).
2. **Stage B:** Additive Prisma migration (`slotMode`, `maxCapacity`, `bookedCount`, queue fields, `queue_audit_events`) + Consultation Window CRUD + capacity-locked booking API.
3. **Stage C:** Deterministic `QueueEngineService` (ETA ranges, locks, manual reorder, walk-in, delay, check-in, no-show, audit logs) + unit/concurrency tests.
4. **Stage D:** UI integrations in Doctor App (`Consultation Window` slot mode + `Maximum Patients` conditional field + Live Queue controls), Patient App (window booking + confirmation card + live queue tracking), Doctor Web, and Admin Web.
5. **Stage E:** Dynamic 15-minute `NotificationQueue` reminder rescheduling + optional backend-only Gemini advisory insights.
6. **Stage F:** Full regression testing (20 new scenarios + existing fixed-slot, family, and pet tests), responsive 360dp/393dp/412dp checks, and production readiness review.

---

## 6. Security & Privacy Guarantees

- Strict separation between booking account (`patientProfileId`), `familyMemberId`, and `petId`.
- Patients only receive their own `queueNumber`, `currentPosition`, `patientsAhead`, and ETA range — **never** other patients' names, diagnoses, or priority reasons.
- Doctors only access queue sessions belonging to their `doctorProfileId`.
- Admin Web accesses operational capacity/delay metrics and audit events without unnecessary PHI.
