# CareID Doctor App — SmartQueue AI Navigation Fix & Physical Device QA

**Date:** 2026-12-19  
**Device:** `0025565BN000479`  
**Local Doctor Package:** `com.careid.doctor.localtest` (`versionCode=1`)  
**Local API:** `http://127.0.0.1:3001/api/v1` (via `adb reverse tcp:3001 tcp:3001`)  
**Production Impact:** **NONE** — `com.careid.doctor` (`versionCode=2011`), `com.example.care_id_doctor_app` (`versionCode=11`), and production backend (`161.97.89.183`) remained completely untouched.

---

## 1. Original Problem & Root Cause

### Navigation Root Cause
Both SmartQueue screens already existed in the codebase:
- `ScheduleSlotsScreen` (`lib/features/profile_settings/schedule_slots_screen.dart`) — registered as `AppRoutes.scheduleSlots` in `lib/main.dart:411-412`, supports `FIXED_SLOT` / `CONSULTATION_WINDOW` configuration, `maxCapacity`, and links to `LiveQueueScreen` on each `CONSULTATION_WINDOW` card (`line 600–615`).
- `LiveQueueScreen` (`lib/features/appointments/live_queue_screen.dart`) — supports queue entries, queue numbers, ETA, `Start`/`Pause Queue`, delay offsets, `Check In`/`Start`/`Complete`/`Lock`/`Priority`/`Move Up`, **SmartQueue AI Policy** bottom sheet (`Icons.tune`, `line 237`), and **Queue Audit History** bottom sheet (`Icons.history`, `line 238`).

**Why doctors could not find them:**
1. The **Schedule** bottom-navigation tab opens `AppointmentsOverviewScreen` (`lib/features/appointments/appointments_overview_screen.dart`), which had **zero** navigation links to `AppRoutes.scheduleSlots` or `LiveQueueScreen`.
2. `AppRoutes.scheduleSlots` was only reachable from `DoctorSettingsHubScreen` (Profile → Settings Hub).
3. `LiveQueueScreen` was only reachable from a `CONSULTATION_WINDOW` card inside `ScheduleSlotsScreen`.

### Sliders Icon (`Icons.tune_rounded`) Root Cause
- In `appointments_overview_screen.dart:702-725`, the circular sliders icon was a stub calling `ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Filter preferences')))`.
- It was **not** intended for SmartQueue navigation; it was an unimplemented appointment filter button.

---

## 2. Changes Made

**File modified:** `D:\careid\CAREID_doctor_app\lib\features\appointments\appointments_overview_screen.dart`

1. **SmartQueue quick-action row (`_buildSmartQueueActionsRow`)** placed directly under the `Clinical Appointments` header (for non-veterinarian accounts, preserving bottom nav and existing tabs/cards):
   - **Availability** (outlined CareID button, `Icons.calendar_month_rounded`) → navigates directly to `AppRoutes.scheduleSlots` (`ScheduleSlotsScreen`).
   - **Live Queue** (teal CareID button, `Icons.queue_rounded`) → fetches real `CONSULTATION_WINDOW` slots from `GET /api/v1/schedules/me/slots` (next 30 days):
     - `0` windows → opens **No Consultation Windows Found** empty-state bottom sheet with a **Manage Availability** CTA.
     - `1` window → opens `LiveQueueScreen` directly.
     - `> 1` windows → opens **Select Consultation Window** bottom sheet listing real slots (`slotDate · startTime–endTime · bookedCount/maxCapacity · queueStatus`).
     - API failure → displays an error `SnackBar` (never fabricates queue data).
2. **Restored sliders icon (`_openFilterPreferencesSheet`)**:
   - Opens **Filter Appointments** bottom sheet with **Consultation Type** (`All Types`, `In-Person`, `Video / Virtual`), **Selected Date Only** toggle, `Reset`, and `Apply Filters`.
   - Shows an active-filter indicator dot when a non-default filter is applied.
3. **No redesign, no new bottom-nav tab, no changes to `LiveQueueScreen` or `ScheduleSlotsScreen` contracts.**

---

## 3. Analysis & Test Results

| Check | Status | Details |
|---|---|---|
| `flutter analyze` (3 touched/related files) | **PASS** | `0` errors, `0` new warnings (`2` pre-existing unused-symbol warnings in `appointments_overview_screen.dart`: `hasTealDot`, `_buildAvatarFallback`) |
| `flutter test` (full Doctor App suite) | **FAIL (pre-existing)** | `482` passed, `49` pre-existing failures. Checked directly: `appointments_date_filter_test.dart` asserts an older variable name `final baseList = dateFiltered;`; `appointments_overview_test.dart` times out on `pumpAndSettle` against an unmocked `CircularProgressIndicator`. |
| Local APK build (`assembleDebug` `-PlocalTestBuild=true`) | **PASS** | Built in `68.8s` (`220,883,211` bytes), `applicationId: com.careid.doctor.localtest`, `USE_LOCAL_BACKEND=true`, `API_BASE_URL=http://127.0.0.1:3001/api/v1` |

Saved APK: `D:\careid\audit_reports\local_test_builds\careid_doctor_smartqueue_navigation_fixed_local.apk`

---

## 4. Physical Device Verification (`0025565BN000479`)

| Step | Status | Evidence |
|---|---|---|
| Install `-r` preserving app data | **PASS** | `Performing Streamed Install / Success`; `Dr. Biswa Pradhan` login preserved |
| Production app isolation | **PASS** | `com.careid.doctor` (`versionCode=2011`) and `com.example.care_id_doctor_app` (`versionCode=11`) untouched |
| `adb reverse tcp:3001 tcp:3001` | **PASS** | `UsbFfs tcp:3001 tcp:3001` active; local backend `/api/v1/health` returned `200` |
| Home → Schedule | **PASS** | Shows `Clinical Appointments`, `Availability`, `Live Queue`, existing tabs, date selector, search, `Today's Caseload`, `Sync with Hospital EHR`, `Upcoming Dates` (`doc_nav_02_schedule.png`) |
| Sliders icon → Filter Appointments | **PASS** | Opens bottom sheet with `All Types`, `In-Person`, `Video / Virtual`, `Selected Date Only`, `Reset`, `Apply Filters` (`doc_nav_03_filter_sheet.png`) |
| Schedule → Availability (`ScheduleSlotsScreen`) | **PASS** | Opens `Schedule & Manual Slots` displaying real local backend slots (`2026-12-21 09:00–09:30` etc.) and `+ Create Manual Slot` (`doc_nav_04_availability.png`) |
| Schedule → Live Queue (no windows) | **PASS** | Displays honest empty state `No Consultation Windows Found` with `Manage Availability` CTA (`doc_nav_05_live_queue.png`) |
| Consultation Window → Live Queue → Policy → Audit (populated window) | **NOT_TESTED** | `Dr. Biswa Pradhan` has only `FIXED_SLOT` slots in the next 30 days on local DB; no synthetic window was created on the doctor's schedule unprompted |

### Captured Screenshots
- `D:\careid\audit_reports\local_test_screenshots\doc_nav_02_schedule.png`
- `D:\careid\audit_reports\local_test_screenshots\doc_nav_03_filter_sheet.png`
- `D:\careid\audit_reports\local_test_screenshots\doc_nav_04_availability.png`
- `D:\careid\audit_reports\local_test_screenshots\doc_nav_05_live_queue.png`

---

## 5. Remaining Notes
- To interactively test **Live Queue**, **SmartQueue AI Policy** (`Manual`/`Autonomous` + priority toggles), and **Queue Audit History** on device, create a Consultation Window using **Availability → + Create Manual Slot** (choosing `Consultation Window` and setting `maxCapacity`), then tap **Live Queue** from either the window card or the **Schedule** tab.
