# CareID — Slot Edit API Validation & Prefill Fix QA

**Date:** `2026-12-20`  
**Reported Error:** `property scheduleId should not exist`  
**Device:** `0025565BN000479`  
**Production Backend Changed:** **NO** (backend DTO whitelist validation remained strict and untouched)

---

## 1. Confirmed Root Causes
1. **`property scheduleId should not exist`:**
   - Backend `UpdateManualSlotDto` (`backend/src/modules/schedule/presentation/dto/create-schedule.dto.ts:199`) intentionally omits `scheduleId` (only `POST /schedules/me/slots` accepts it).
   - Both **Doctor Web** (`ScheduleManagementPage.tsx:424`) and **Doctor App** (`schedule_slots_screen.dart:401`) unconditionally included `scheduleId` in `PATCH /schedules/me/slots/:slotId` update payloads.
2. **Consultation Window end-time overwrite:**
   - In **Doctor App** (`schedule_slots_screen.dart:257-259, 302-304`), changing `consultationService` or `startTime` unconditionally overwrote `endTime` with `startTime + svc.durationMinutes` even when `slotMode == 'CONSULTATION_WINDOW'`.

## 2. Files Modified
- `D:\careid\doctor_web\src\pages\settings\ScheduleManagementPage.tsx`: Omit `scheduleId` on `PATCH` (`editingSlot != null`); keep `scheduleId` on `POST` create.
- `D:\careid\CAREID_doctor_app\lib\features\profile_settings\schedule_slots_screen.dart`:
  - Send `scheduleId` only when `existing == null`.
  - Preserve `endTime` when `slotMode == 'CONSULTATION_WINDOW'` during service/start-time changes.

## 3. Build, Deployment & Device Verification

| Check | Status | Evidence |
|---|---|---|
| Backend DTO whitelist preserved | **PASS** | `UpdateManualSlotDto` untouched; rejects unexpected properties |
| Doctor Web `tsc -b && vite build` | **PASS** | `11.44s`, `assets/index-CkHn_cwK.js` |
| Doctor Web backup & deploy | **PASS** | Backup `doctor_web_pre_smartqueue_20261220_011430.tar.gz` (`6.9M`); `DOCTOR_WEB_HTTP=200`, `LIVE_QUEUE_ROUTE_HTTP=200` |
| Flutter `analyze schedule_slots_screen.dart` | **PASS** | `No issues found!` (`35.4s`) |
| Doctor App prod ARM64 release build | **PASS** | `com.careid.doctor`, `versionCode=2013`, `41.5 MB` (`CareID_Doctor_ARM64_Release.apk`) |
| Doctor App in-place install (`adb install -r`) | **PASS** | `2012 → 2013`, signature `[47bf44d9]` exact match, zero data cleared |
| Doctor App clean launch | **PASS** | `monkey` launched `com.careid.doctor` cleanly |
| Authenticated live production slot edit save | **NOT_TESTED** | Avoided modifying real production slot/bookings during smoke testing |
