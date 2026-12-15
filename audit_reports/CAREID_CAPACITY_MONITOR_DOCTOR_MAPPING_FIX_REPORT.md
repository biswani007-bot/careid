# CareID Admin Web — Capacity Monitor Doctor Mapping & Scheduling Consistency Fix Report

**Date:** 15 December 2026  
**Environment:** Local Docker Integration (`http://localhost:5174` / API `http://localhost:3001/api/v1` / PostgreSQL `careid_integration_db`)  
**Facility Verified:** `Metro General Hospital` (`a689df60-58c1-4213-bbd6-5421f9cc49ef`)  
**Status:** **FIXED & VERIFIED LIVE**

---

## 1. Root Cause Analysis

1. **Active Doctors showed `0`:** `AdminCapacityMonitoring.tsx` previously relied on `facilityService.getLiveFacilities()`, which stripped `facilityType`, `capabilities`, and `doctorsCount` down to `{ id, name, code, status }`. As a result, Capacity Monitor never received mapped doctor counts.
2. **Department showed `General Services`:** Because `facilityType` and `capabilities` were stripped by `getLiveFacilities()`, every row fell back to `'General Services'`.
3. **Facility filter dropdown had fake hospital names:** The `<select>` filter contained 4 hardcoded non-existent options (`Mount Sinai Main Hospital`, `Manhattan Specialty Surgical`, `Queens Ambulatory & Diagnostic`, `Brooklyn Health Center`).
4. **Misleading `UNDERUTILIZED` status:** Facilities with `totalSlots === 0` displayed `UNDERUTILIZED` even though no schedule slots exist.

---

## 2. Database Evidence (`careid_integration_db`)

- **Metro General Hospital (`a689df60-58c1-4213-bbd6-5421f9cc49ef`):**
  - `facility_type`: `HOSPITAL` (`VERIFIED`)
  - `doctor_facilities` active mapped doctors (`is_active = true`, `deleted_at IS NULL`): **`6`** (5 `HUMAN_HEALTHCARE` + 1 `VETERINARY_MEDICINE`, all `VERIFIED`)
  - `appointments` for facility: `10`
- **`doctor_schedule_slots`:** Only `3` total rows exist across the entire DB, and the table **does not have a `facility_id` column** — so `0 / 0` slots (`0%` utilization) is truthfully reported per facility instead of fabricating rosters.

---

## 3. Before vs After (`Metro General Hospital`)

| Metric | Before | After (Live Verified) |
|---|---|---|
| Facility Details Active / Mapped Doctors | `6` / `6` | `6` / `6` |
| Capacity Monitor Active Doctors | **`0 doctors`** | **`6 doctors`** |
| Capacity Monitor Department | `General Services` | **`Cardiology Department`** |
| Slots (Booked / Total) | `0 / 0` | `0 / 0` (truthful — no `facility_id` on schedule slots) |
| Utilization Rate | `0%` | `0%` |
| Operational Status | `UNDERUTILIZED` | **`NO SCHEDULE`** |
| Facility Filter Dropdown | 4 hardcoded fake hospitals | **22 dynamic options** (`All Hospital Facilities` + 21 live facilities) |

*Zero-doctor control row (`QA-ADMIN-E2E-20261215 Clinic Edited`): `Specialty Clinic`, `0 doctors`, `0 / 0`, `0%`, `NO SCHEDULE`.*

---

## 4. Exact Metric Definitions

- **Active Doctors:** Count of unique (`Set` by doctor ID), active-mapping (`isActive !== false`), non-deleted, non-suspended, non-rejected doctors returned by `GET /api/v1/facilities/:id/doctors` (same authoritative source as Facility Details).
- **Department:** First real capability/department from `facility.capabilities[0]`, falling back to `facility.facilityType` (`Hospital Campus`, `Specialty Clinic`, etc.).
- **Slots (Booked / Total) & Utilization:** Truthfully `0 / 0` (`0%`) where `doctor_schedule_slots` lacks per-facility linkage (no fabricated rosters, no division by zero).
- **Operational Status:** `NO SCHEDULE` when `totalSlots === 0`; otherwise `HIGH_DEMAND` (`>80%`), `UNDERUTILIZED` (`<30%`), or `OPTIMAL`.

---

## 5. Files Modified

- `D:\careid\Admin_web\src\components\operations\AdminCapacityMonitoring.tsx`

*(Zero backend, schema, OTP `123456`, or existing data modifications.)*

---

## 6. Build & Live Browser Verification

- **`careid-integration-admin-web` rebuild (`--no-deps`):** **PASS (42s, exit 0)**
- **Console errors:** **`0`**
- **Failed requests on `/admin/operations/capacity`:** **`0`**
- **Responsive layout (`1280 × 800` and capped webview):** Zero horizontal page overflow; table fits cleanly at `1280×800` and scrolls internally at narrower widths.
- **Host-verified screenshot:** `browser_evidence/a4849861-c379-4381-94a7-e057e01e2898/final_step_10.png`

---

## 7. Remaining Limitation

- Per-facility slot & booked consultation utilization (`Slots (Booked / Total)`) requires a backend/schema linkage (`facility_id` on `doctor_schedule_slots` or a dedicated facility capacity endpoint). Until that backend contract exists, Capacity Monitor truthfully reports `0 / 0` (`0%`, `NO SCHEDULE`).
