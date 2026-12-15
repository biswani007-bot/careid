# CareID — Doctor Web & Admin Capacity Monitor Slot Synchronization Fix Report

**Date:** 15 December 2026  
**Environment:** Local Docker Integration (`http://localhost:5173`, `http://localhost:5174`, API `http://localhost:3001/api/v1`, PostgreSQL `careid_integration_db`)  
**Doctor / Facility Verified:** `Dr. Sarah Jenkins` (`771bee09-3092-4599-9e76-fc31f97f7d05`) → `Metro General Hospital` (`a689df60-58c1-4213-bbd6-5421f9cc49ef`)  
**Status:** **FIXED & VERIFIED LIVE**

---

## 1. Root Cause Analysis

1. **Two Separate Slot Tables:** Legacy `doctor_schedule_slots` has only `3` rows (no `facility_id`). Doctor Web `/settings/schedule` actually writes to **`schedules`** (`36` rows) and **`generated_slots`** (`360` rows: `323 AVAILABLE`, `31 BOOKED`, `6 CANCELLED`).
2. **All `schedules` Have `facility_id = NULL`:** Dr. Sarah Jenkins' manual slot (`690541d0-bca7-45b8-a530-d93d2bba1330`, `2026-12-15`, `18:00–18:30`, `AVAILABLE`, `MANUAL`) lives under schedule `4b9dfce6-dab8-4205-b2b0-dd4c3959d2bd`, where `facility_id` is `NULL`.
3. **Capacity Monitor Didn't Query Schedules:** `AdminCapacityMonitoring.tsx` previously reported `0 / 0` slots because it did not query `GET /api/v1/schedules?isActive=true` or `GET /api/v1/schedules/:id/slots`.
4. **Veterinary Isolation Catch:** During the first verification pass, `Metro General Hospital` showed `0 / 25` because `GET /api/v1/facilities/:id/doctors` omits `clinicalPracticeType`, allowing Dr. Biswann Prhan's `24` veterinary slots to be counted. Resolved by loading `clinicalPracticeType` from `GET /api/v1/admin/doctors?limit=100` and excluding veterinary schedules from human hospital capacity.

---

## 2. Actual PostgreSQL Slot Evidence

- **Dr. Sarah Jenkins (`771bee09-3092-4599-9e76-fc31f97f7d05`, `HUMAN_HEALTHCARE`):**
  - Mapped active facilities: **EXACTLY `1`** → `Metro General Hospital` (`a689df60-58c1-4213-bbd6-5421f9cc49ef`)
  - Slots from `2026-12-15` onward:
    - `690541d0-bca7-45b8-a530-d93d2bba1330` — `2026-12-15`, `18:00–18:30`, `AVAILABLE`, `MANUAL` (**counted**)
    - `2028-06-12`, `11:00–11:30`, `CANCELLED`, `MANUAL` (**excluded**)
- **Dr. Biswann Prhan (`4725e252-ff09-43ce-84dc-655cb05c872f`, `VETERINARY_MEDICINE`):**
  - `24` upcoming veterinary slots (**excluded** from human hospital capacity)

---

## 3. Facility Attribution & Lifecycle Logic

Implemented in `D:\careid\Admin_web\src\components\operations\AdminCapacityMonitoring.tsx`:

- **Explicit facility link first:** If `schedule.facilityId` is set, attribute slots strictly to that facility.
- **Unambiguous single-facility fallback:** If `schedule.facilityId` is `NULL`, attribute **only** when the doctor has **exactly `1` active facility mapping** (never duplicates slots across multiple hospitals).
- **Strict human/veterinary isolation:** Skips schedules whose `doctorProfileId` has `clinicalPracticeType` containing `'VET'`.
- **Reporting window:** `today` (`YYYY-MM-DD`) through `today + 30 days`.
- **Deduplication:** Tracks `seenSlotIds` per facility via `Set<string>()`.
- **Eligible statuses:** `BOOKED` → `bookedSlots`; `AVAILABLE` → `availableSlots`; `CANCELLED` / `BLOCKED` / `UNAVAILABLE` excluded; `totalSlots = bookedSlots + availableSlots`; `utilizationRate = totalSlots > 0 ? Math.round((bookedSlots / totalSlots) * 100) : 0`.

---

## 4. Before vs After Verification (`1280 × 800`)

| Metric | Before | After (Live Verified) |
|---|---|---|
| Top KPI: `Total Doctor Slots` | `0` | **`1`** |
| Top KPI: `Booked Consultations` | `0` | **`0`** |
| Top KPI: `Average Utilization` | `0%` | **`0%`** |
| Top KPI: `Vacant / Open Slots` | `0` | **`1`** |
| `Metro General Hospital` — Active Doctors | `6 doctors` | **`6 doctors`** |
| `Metro General Hospital` — Department | `Cardiology Department` | **`Cardiology Department`** |
| `Metro General Hospital` — Slots | **`0 / 0`** | **`0 / 1`** |
| `Metro General Hospital` — Status | `NO SCHEDULE` | **`UNDERUTILIZED`** |
| `QA-ADMIN-E2E-20261215 Clinic Edited` | `0 / 0`, `NO SCHEDULE` | **`0 / 0`, `NO SCHEDULE`** |
| Console Errors / Failed Requests | `0` / `0` | **`0` / `0`** (`50` requests observed) |

- **Files modified:** `D:\careid\Admin_web\src\components\operations\AdminCapacityMonitoring.tsx`
- **Build:** `careid-integration-admin-web` rebuilt (`--no-deps`, 42s, exit 0).
- **Host-verified screenshot:** `browser_evidence/d122d20d-b756-460f-9652-59cb2e1d320b/final_step_16.png`

---

## 5. Remaining Limitation

- Doctors mapped to **`>= 2` active facilities** whose schedules still have `facility_id = NULL` are intentionally excluded until `facility_id` is explicitly populated on `schedules`, preventing false cross-facility duplication.
- Backend, PostgreSQL schema/records, OTP `123456`, and existing UI/UX remain untouched.
