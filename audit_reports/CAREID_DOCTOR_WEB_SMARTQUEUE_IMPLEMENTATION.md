# CareID — Doctor Web SmartQueue Implementation Report

**Date:** `2026-12-20`  
**Project:** `D:\careid\doctor_web`  
**API Base URL:** `VITE_API_BASE_URL=https://careapi.vnvision.in`

## 1. Existing Functionality Reused
- `Settings → Schedule → Clinic Schedule & Hours` (`ScheduleManagementPage.tsx`) — preserved without duplication.
- Existing `apiClient` JWT auth + 401 refresh queue.
- Existing `scheduleService.listMySlots` for `CONSULTATION_WINDOW` discovery.

## 2. Files Added / Modified
- **Added:** `src/services/queueService.ts` — typed wrapper for existing SmartQueue backend endpoints (`/api/v1/queue/sessions/:slotId`, `/state`, `/delay`, `/policy`, `/optimization`, `/optimization/apply`, `/prediction-status`, `/audit`, `/entries/:appointmentId/{check-in,start,complete,lock,priority,reorder}`).
- **Added:** `src/pages/schedule/LiveQueuePage.tsx` — Consultation Window selector, Live Queue table (Q#, Pos, Patient Name, Status, ETA, Check In, Start, Complete, Lock/Unlock, Priority/Routine, Move Up), Prediction Status strip, SmartQueue AI Policy panel (`MANUAL`/`AUTONOMOUS` + senior/accessibility/follow-up toggles), Optimization Preview & Apply, Audit History panel, honest empty/error/loading states.
- **Modified:** `src/routes/index.tsx` — registered `/live-queue`.
- **Modified:** `src/components/layout/Sidebar.tsx` — added **Live Queue** (`ListOrdered` icon) matching existing sidebar design.
