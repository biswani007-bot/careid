# CareID SmartQueue AI — Automatic Senior Priority (Age 60+) Audit

**Date:** 2026-12-20  
**Mode:** Strict **READ-ONLY AUDIT** (zero code changes, zero schema/migration changes, zero DB mutations, zero deployments, zero APK rebuilds, zero PHI exposed).

---

## Executive Summary

The codebase contains a **senior priority feature flag and deterministic score** (`seniorEligible`, `enableSeniorPriority`, `seniorAgeThreshold`), **NOT automatic age ≥ 60 senior priority**.

- The backend **never reads `patientProfile.dateOfBirth` or `familyMember.dateOfBirth`** anywhere in `src/modules/schedule/`.
- `seniorAgeThreshold` defaults to **`65`** (not `60`) and is **stored but never evaluated** anywhere in the codebase.
- `seniorEligible` is persisted solely from the caller-supplied boolean `Boolean(dto.seniorEligible)` during booking (`queue-engine.service.ts:681`) and walk-in creation (`queue-engine.service.ts:1154`).
- `enableSeniorPriority` defaults to **`false`**, and `queueMode` defaults to **`MANUAL`** (no automatic reordering).
- On production, **all** consultation windows (`2/2`) are `MANUAL` with `priority_policy = NULL`, and **all** queued appointments (`3/3`) have `priority_level = 'ROUTINE'` and `senior_eligible = false`.

---

## Audit Matrix

| Requirement | Status | Evidence |
|---|---|---|
| Senior priority feature exists | **PASS** | `queue-advisory.service.ts:18,102,132-134` (`SENIOR_CITIZEN_POLICY`, score `600`); `queue-engine.service.ts:235-236,437,443,681,1154`; `queue.dto.ts:56,179,228,235` |
| Automatic age ≥ 60 detection | **FAIL** | Zero `dateOfBirth` / `birthDate` / `calculateAge` references in `backend/src/modules/schedule/`; `seniorEligible` only copies `Boolean(dto.seniorEligible)` (`queue-engine.service.ts:681,1154`); `seniorAgeThreshold` defaults to `65` (`queue-engine.service.ts:246`) and is never read. |
| No doctor approval required | **FAIL** | Requires doctor/admin to enable both `queueMode: 'AUTONOMOUS'` AND `enableSeniorPriority: true` (`queue-engine.service.ts:420,428,443`), plus caller must supply `dto.seniorEligible: true`. |
| Age 59 remains normal | **FAIL / NOT VERIFIED** | No age calculation or test exists. |
| Age 60 receives priority | **FAIL / NOT VERIFIED** | No age calculation or test exists. |
| Senior patient moves ahead of waiting normal patients | **PARTIAL** | Only when **all three** hold: `dto.seniorEligible: true`, `queueMode === 'AUTONOMOUS'`, and `priorityPolicy.enableSeniorPriority === true` (`queue-advisory.service.ts:132-134`, `queue-engine.service.ts:428-478`). Does **not** happen automatically by age. |
| Same-priority booking order preserved | **PASS** | `QueueAdvisoryService.buildOptimizationPlan` breaks score ties by `currentPosition`, then `queueNumber` (`queue-advisory.service.ts:141-147`). |
| Queue order persisted | **PASS** | `recalculateAndPersist` persists `currentPosition`, `etaStartUtc`, `etaEndUtc`, `displacedCount`, and `queueVersion` inside `$transaction` with `FOR UPDATE` (`queue-engine.service.ts:518-529,616`). |
| MANUAL mode behavior | **VERIFIED** | Preserves existing order and calculates ETAs only; no automatic reordering (`queue-engine.service.ts:424-426,488`). Doctor can preview (`previewOptimization`) and apply (`applyOptimization`) manually. |
| AUTONOMOUS mode behavior | **VERIFIED** | Runs `buildOptimizationPlan` + `validateOptimizationPlan` deterministically inside `recalculateAndPersist` (`queue-engine.service.ts:428-479`), updates `currentPosition`, increments `displacedCount`, and logs `AUTONOMOUS_REORDER` audit events (`queue-engine.service.ts:531-544`). |
| Emergency priority preserved | **PASS** | `DOCTOR_PRIORITY` scores `900` > `ACCESSIBILITY_POLICY` (`700`) > `SENIOR_CITIZEN_POLICY` (`600`) > `FOLLOW_UP` (`400`) > `FIFO_ORDER` (`100`), with `STARVATION_PROTECTION` at `1000` (`queue-advisory.service.ts:122-139`). |
| Active consultation protected | **PASS** | `IN_PROGRESS` entries are excluded from reordering (`queue-advisory.service.ts:64,77,107,152`; `queue-engine.service.ts:464`). |
| Doctor locks respected | **PASS** | `isPositionLocked` entries stay pinned in `buildOptimizationPlan` (`queue-advisory.service.ts:115,153-155`), rejected if moved in `validateOptimizationPlan` (`queue-advisory.service.ts:84-86`), and pinned in `calculateQueueEtas` (`queue-engine.service.ts:101`). |
| Family-member identity isolation | **PASS (booking) / FAIL (age)** | Booking rejects both `familyMemberId` and `petId` (`queue-engine.service.ts:585-594`), but never reads the family member's DOB for senior eligibility. |
| Doctor App queue display | **VERIFIED** | `CAREID_doctor_app/lib/features/appointments/live_queue_screen.dart:95,158` reads/toggles `enableSeniorPriority` from the authoritative backend session. |
| Doctor Web queue display | **VERIFIED** | `doctor_web/src/pages/schedule/LiveQueuePage.tsx:95-96,267,364-365` and `doctor_web/src/services/queueService.ts:18,21,37,103-104` read/update `queueMode` and `enableSeniorPriority`. |
| Patient App queue display | **VERIFIED** | No `seniorEligible` / `enableSeniorPriority` UI references in Patient App; consumes backend-returned queue status (`queueNumber`, `currentPosition`, ETA). |
| Production configuration | **VERIFIED** | Read-only PostgreSQL check: `generated_slots` (`slot_mode = 'CONSULTATION_WINDOW'`): **`2` rows, both `queue_mode = 'MANUAL'`, `priority_policy = NULL`**. `appointments` (`queue_number IS NOT NULL AND is_deleted = false`): **`3` rows, all `priority_level = 'ROUTINE'`, `senior_eligible = false`**. |

---

## Synthetic Ordering Scenario (A=25 #1, B=35 #2, C=70 #3, D=65 #4, E=40 #5)

- **Expected automatic order:** `C (70), D (65), A (25), B (35), E (40)`.
- **Actual current behavior (default / production config):** **`A, B, C, D, E`** (booking/FIFO order — C and D are **not** detected as senior and `queueMode` is `MANUAL` with `enableSeniorPriority: false`).
- **Actual behavior ONLY if `dto.seniorEligible: true` is manually supplied for C & D AND the window is set to `AUTONOMOUS` with `enableSeniorPriority: true`:** `C, D, A, B, E` (assuming no locks or starvation displacements ≥ `2`).

---

## Gemini AI Integration Check

- **Zero dependency on Gemini AI.** `QueueAdvisoryService.buildOptimizationPlan` (`queue-advisory.service.ts:99-189`) is purely deterministic (`source: 'DETERMINISTIC_POLICY'`).
- `getOperationalAdvisory` (`queue-advisory.service.ts:195-272`) only generates non-PHI operational delay text and falls back deterministically when `GEMINI_API_KEY` is missing or times out.

---

## Existing Unit Test Results (Read-Only)

- Command: `npx jest src/modules/schedule/tests/queue-engine.service.spec.ts`
- Result: **`17/17` PASS** (1 suite).
- Confirmed **gap in test coverage:** Existing test `orders accessibility, senior, and follow-up per policy while protecting locked positions & starvation` (`queue-engine.service.spec.ts:282-305`) passes hardcoded `seniorEligible: true`. **No tests exist** for age `59`, `60`, `65`, `70`, turning 60 on appointment date, missing DOB, or automatic `seniorEligible` computation.

---

## Mandatory Final Conclusion

**Q1. Is automatic 60+ senior priority implemented?**  
**NO**

**Q2. Does it work without doctor approval?**  
**NO**

**Q3. Will a newly booked 70-year-old patient automatically move ahead of waiting 25-year-old patients?**  
**NO**

**Q4. Is the feature active in production?**  
**NO** (All `2` production consultation windows are `MANUAL` with `priority_policy = NULL`; all `3` queued appointments have `senior_eligible = false`.)

**Q5. What exact changes are missing?**  
*(Reported only — not implemented.)*
1. **Deterministic age helper (`>= 60` on appointment date):** Add an age-calculation helper that computes age as of `slot.slotDate` from the **clinical subject's** DOB (`patientProfile.dateOfBirth` for `SELF`, `familyMember.dateOfBirth` for `FAMILY_MEMBER`, and `false` for `PET` or missing DOB).
2. **`D:\careid\backend\src\modules\schedule\application\use-cases\queue-engine.service.ts`:**
   - Change default `seniorAgeThreshold` from `65` to `60` (`line 246`).
   - Change default `enableSeniorPriority` policy (or apply deterministic age ≥ 60 priority regardless of `MANUAL` opt-in, per desired product rule) (`line 245`, `lines 420-479`).
   - In `bookConsultationWindow` (`lines 564-685`) and `addWalkIn` (`lines 1111-1157`), fetch the clinical subject's DOB and compute `seniorEligible = ageOnAppointmentDate >= seniorAgeThreshold` server-side instead of trusting `Boolean(dto.seniorEligible)`.
   - Re-evaluate `seniorEligible` during `recalculateAndPersist` if needed so existing waiting entries stay consistent.
3. **`D:\careid\backend\src\modules\schedule\application\use-cases\queue-advisory.service.ts`:**
   - Verify whether `STARVATION_PROTECTION` (default `2` displacements) should still override senior priority, and verify ordering when both seniors and routine patients exist with `FOLLOW_UP` visits (`lines 122-147`).
4. **`D:\careid\backend\src\modules\schedule\tests\queue-engine.service.spec.ts`:**
   - Add automated tests for age `59`, age `60`, turning 60 on appointment date, age `65`, age `70`, missing DOB, family-member DOB isolation, `A(25)/B(35)/C(70)/D(65)/E(40)` booking-order scenario, `MANUAL` vs `AUTONOMOUS`, active `IN_PROGRESS` protection, and locked positions.
5. **Production rollout (when approved):** Configure/migrate default policy on existing/future consultation windows if automatic 60+ priority should apply globally.
