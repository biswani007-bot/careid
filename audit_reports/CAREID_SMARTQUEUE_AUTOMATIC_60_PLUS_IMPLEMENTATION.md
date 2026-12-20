# CareID SmartQueue AI — Automatic Senior Priority (Age 60+) Implementation

**Date:** 2026-12-20  
**Scope:** **BACKEND ONLY** (`D:\careid\backend`).  
**Untouched:** `CAREID_patient_app`, `CAREID_doctor_app`, `doctor_web`, `Admin_web`, Prisma schema, migrations, Gemini AI config, QR, OCR, authentication, and **production** (zero deployments, zero DB changes, zero PM2 restarts).

---

## A. Root Cause
Prior to this implementation:
1. `queue-engine.service.ts` copied caller-supplied `Boolean(dto.seniorEligible)` in both `bookConsultationWindow` and `addWalkIn` without reading any DOB.
2. `normalizePolicy` defaulted `seniorAgeThreshold` to `65` (unused anywhere) and `enableSeniorPriority` to `false`.
3. `recalculateAndPersist` only reordered queues when `queueMode === 'AUTONOMOUS'`, whereas all production consultation windows use `queueMode = 'MANUAL'` with `priority_policy = NULL`.
4. **Two latent bugs discovered during testing:**
   - `IN_PROGRESS` entries were absent from `plan.recommendedOrder`, so sorting by `orderMap.get(id) ?? 9999` pushed active consultations to the end of `workingAppointments` and shifted locked waiting positions.
   - When routine patient `E` booked after two seniors (`C` and `D`), `A` and `B` already had `displacedCount === 2 === maxStarvationDisplacements`, causing starvation protection to retroactively leapfrog `A` and `B` ahead of `C` and `D` (`A → B → C → D → E`).

---

## B. Files Modified

- `D:\careid\backend\src\modules\schedule\application\utils\senior-eligibility.util.ts` *(new)*
  - `DEFAULT_SENIOR_AGE_THRESHOLD = 60`
  - `extractCalendarDateParts`, `calculateCompletedAgeOnDate`, `isSeniorEligibleOnDate`
  - Pure, deterministic, timezone-aware (facility IANA timezone), leap-year-safe, completed-years calculation. Returns `null`/`false` for missing, invalid, or future DOBs. Zero AI/DB/PHI logging.
- `D:\careid\backend\src\modules\schedule\application\use-cases\queue-engine.service.ts`
  - Default `seniorAgeThreshold` changed from `65` → **`60`** (`DEFAULT_SENIOR_AGE_THRESHOLD`).
  - Default `enableSeniorPriority` changed from `false` → **`true`** (explicit `false` opt-out still honored).
  - Added `resolveAuthoritativeSeniorEligibility(tx, params)` reading authoritative DOB server-side in both `bookConsultationWindow` and `addWalkIn` (ignoring client-supplied `dto.seniorEligible`).
  - Updated `recalculateAndPersist`:
    - In `AUTONOMOUS` mode: runs full policy optimization (senior + accessibility + follow-up + doctor priority + starvation protection) and logs `AUTONOMOUS_REORDER`.
    - In `MANUAL` mode: runs **ONLY** automatic senior-priority ordering (when `enableSeniorPriority` is true) without enabling accessibility or follow-up reordering, and logs `SENIOR_PRIORITY_REORDER`.
    - Gates policy reordering on `isPolicyOrExplicitReorder || hasUnseatedHigherPriority` so routine bookings (e.g. `E`, age 40) do not retroactively flip already-seated seniors behind displaced routine entries.
    - Keeps `IN_PROGRESS` sorted at rank `0` and preserves `currentPosition` for both `IN_PROGRESS` and `isPositionLocked` entries.
- `D:\careid\backend\src\modules\schedule\tests\senior-priority-60-plus.spec.ts` *(new)*
  - 18 unit & integration tests covering age boundaries, leap years, timezones, invalid/missing/future DOBs, client spoofing rejection, `FAMILY_MEMBER`/`PET` isolation, walk-ins, `MANUAL` vs `AUTONOMOUS` mode, `C → D → A → B → E` ordering, permanent `queueNumber` stability, `enableSeniorPriority: false` opt-out, and `IN_PROGRESS`/lock protection.

---

## C. Age Calculation & Clinical Identity Resolution
- **Authoritative DOB source:** `patientProfile.dateOfBirth` queried inside the booking/walk-in transaction via `tx.patientProfile.findUnique({ where: { id: patientProfileId }, select: { dateOfBirth: true } })`.
- **Facility-local date:** Uses `slot.slotDate` + `slot.schedule.timezone`. Date-only values stored at UTC midnight preserve their calendar date without shifting backward in negative UTC offsets.
- **Identity isolation:**
  - `SELF`: uses the patient's own `patientProfile.dateOfBirth`.
  - `FAMILY_MEMBER`: `model FamilyMember` (`schema.prisma:253-293`) has **no `dateOfBirth` column** and no linked `PatientProfile` FK; the resolver strictly returns `false` rather than borrowing the booking account holder's DOB.
  - `PET`: strictly returns `false`.
- **No DOB exposure:** DOB is never added to API responses or logs.

---

## D. Priority Engine & E. Mode Behavior
- Existing deterministic weights in `QueueAdvisoryService.buildOptimizationPlan` preserved unchanged:
  - `STARVATION_PROTECTION` (`1000`) > `DOCTOR_APPROVED_PRIORITY` (`900`) > `ACCESSIBILITY_POLICY` (`700`) > `SENIOR_CITIZEN_POLICY` (`600`) > `FOLLOW_UP_EFFICIENCY` (`400`) > `FIFO_ORDER` (`100`).
- **Synthetic scenario** (`A=25 #1, B=35 #2, C=70 #3, D=65 #4, E=40 #5`):
  - **Actual order in `MANUAL` mode (`priority_policy = NULL`):** **`C → D → A → B → E`** (permanent `queueNumber` stays `A=1, B=2, C=3, D=4, E=5`; audit action `SENIOR_PRIORITY_REORDER`).
  - **Actual order in `AUTONOMOUS` mode (`priority_policy = NULL`):** **`C → D → A → B → E`** (audit action `AUTONOMOUS_REORDER`).
  - Accessibility/follow-up flags do **not** reorder in `MANUAL` mode.
  - `IN_PROGRESS` consultations and `isPositionLocked` positions are never moved.

---

## F. API Compatibility
- Zero breaking changes to request or response DTOs.
- Existing Doctor App, Doctor Web, and Patient App APIs continue returning `queueNumber`, `currentPosition`, `priorityLevel`, `seniorEligible`, `etaStartUtc`, `etaEndUtc`, and `status` with zero frontend changes required.

---

## G. Test Results
- `cd D:\careid\backend; npm run build` → **`nest build` exit `0`**.
- `npx jest src/modules/schedule/tests/senior-priority-60-plus.spec.ts src/modules/schedule/tests/queue-engine.service.spec.ts` → **`2/2` suites PASS, `35/35` tests PASS** (`17/17` existing baseline + `18/18` new automatic 60+ tests).

---

## H. Status Breakdown
- **Implemented & Unit/In-Memory Integration Tested:** Age calculation helper, `SELF` booking + walk-in server-side derivation, default threshold `60`, default `enableSeniorPriority: true`, `MANUAL` and `AUTONOMOUS` senior ordering, `IN_PROGRESS`/lock protection, `C → D → A → B → E` ordering, permanent `queueNumber`, `FAMILY_MEMBER`/`PET` non-borrowing isolation, explicit `enableSeniorPriority: false` opt-out.
- **Schema Limitation (Blocked without schema + frontend change):** `FamilyMember` has no `dateOfBirth` column in `schema.prisma`, so dependent family members safely default to `seniorEligible = false` rather than borrowing the guardian's DOB.
- **Not Executed:** Live PostgreSQL container integration test was not re-run in this session (in-memory transactional DB mock covered full `QueueEngineService` booking/walk-in/recalculate flows).
- **Production:** **NOT modified, NOT deployed.**

---

## I. Deployment Readiness
- **Ready for controlled, separately approved backend-only deployment** (requires fresh PG 18 backup + backend tarball + `nest build` + `pm2 reload careid-backend`).
- **No DB migration or slot-mode change required:** Existing production consultation windows (`MANUAL`, `priority_policy = NULL`) will automatically apply 60+ senior priority for `SELF` bookings immediately upon backend deployment.

---

## Mandatory Final Answers

**Q1. Does the backend automatically detect patients aged 60+?** **YES** (for `SELF` bookings with a valid `patientProfile.dateOfBirth`)  
**Q2. Is the correct clinical patient's DOB used?** **YES** (`SELF` reads `patientProfile.dateOfBirth`; `FAMILY_MEMBER` returns `false` rather than borrowing the booking account holder's DOB because `FamilyMember` has no DOB column; `PET` returns `false`)  
**Q3. Is doctor approval unnecessary for age-based eligibility?** **YES**  
**Q4. Does a 70-year-old automatically move ahead of waiting normal-priority patients?** **YES** (unless blocked by `IN_PROGRESS`, doctor lock, `DOCTOR_PRIORITY`, `STARVATION_PROTECTION`, or explicit `enableSeniorPriority: false`)  
**Q5. Does automatic senior ordering work in MANUAL mode?** **YES** (senior priority only, without enabling unrelated accessibility/follow-up autonomous optimizations)  
**Q6. Does it work in AUTONOMOUS mode?** **YES**  
**Q7. Are existing frontend APIs compatible without app/web modifications?** **YES**  
**Q8. Has production been modified?** **NO**
