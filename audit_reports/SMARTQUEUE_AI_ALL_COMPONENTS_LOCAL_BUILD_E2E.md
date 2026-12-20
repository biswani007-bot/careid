# CareID SmartQueue AI — All 5 Components Local Build & E2E Report

**Date:** 2026-12-19  
**Environment:** Local Docker Integration (`http://localhost:3001/api/v1`) + Android Device `0025565BN000479`  
**Production Impact:** **NONE** — Production backend (`161.97.89.183`), production databases, and production Android apps (`com.careid.doctor` `2011`, `com.example.care_id_doctor_app` `11`) remained completely untouched.

---

## 1. Component Build & Runtime Matrix

| Component | Target URL / Package | Build Status | Runtime / Smoke Status | Key Evidence |
|---|---|---|---|---|
| **NestJS Backend** | `http://localhost:3001/api/v1` | PASS (`prisma validate`, `tsc --noEmit` 0 errors) | PASS (`careid-integration-backend` healthy, HTTP `200`) | `/api/v1/health` returned `200 OK`; full SmartQueue E2E script passed |
| **Doctor Web** | `http://localhost:5173` | PASS (`npm run build` exit 0, Docker `--no-deps` rebuilt) | PASS (HTTP `200`, renders `/auth/login`, no fatal console errors) | Rebuilt image created `2026-12-19` with `ScheduleManagementPage.tsx` `CONSULTATION_WINDOW` support |
| **Admin Web** | `http://localhost:5174` | PASS (`npm run build` exit 0, Docker `--no-deps` rebuilt) | PASS (HTTP `200`, renders login portal, CORS `204` / expected pre-login `401` to `:3001`) | Rebuilt image created `2026-12-19` with `AdminQueueMonitorCard.tsx` |
| **Doctor Flutter App (Local Test)** | `com.careid.doctor.localtest` (`versionCode=1`) | PASS (`assembleDebug` 219.6s) | PASS (Installed side-by-side & launched `MainActivity`) | Built with `-PlocalTestBuild=true` + `USE_LOCAL_BACKEND=true` + `API_BASE_URL=http://127.0.0.1:3001/api/v1` |
| **Patient Flutter App (Local Test)** | `com.careid.patient.localtest` (`versionCode=1`) | PASS (`assembleDebug` 162.6s) | PASS (Installed side-by-side & launched `MainActivity`) | Built with `-PlocalTestBuild=true` + `USE_LOCAL_BACKEND=true` + `API_BASE_URL=http://127.0.0.1:3001/api/v1` |

---

## 2. Isolated Local-Test Android APKs

To protect the installed production applications and avoid any production FCM registration, both `android/app/build.gradle.kts` files were updated with an **opt-in** `-PlocalTestBuild=true` Gradle property that:
- Sets `applicationId` to `com.careid.doctor.localtest` / `com.careid.patient.localtest`.
- Conditionally skips applying `com.google.gms.google-services` (so local-test builds never register production FCM tokens).
- Leaves production builds (without `-PlocalTestBuild=true`) completely unchanged.

Saved artifacts:
- `D:\careid\audit_reports\local_test_builds\careid_doctor_smartqueue_local_test.apk` (`190,649,920` bytes)
- `D:\careid\audit_reports\local_test_builds\careid_patient_smartqueue_local_test.apk` (`206,062,829` bytes)

### Side-by-Side Device Verification (`0025565BN000479`)

- `com.careid.doctor` — `versionCode=2011` (**PRODUCTION — UNTOUCHED**)
- `com.example.care_id_doctor_app` — `versionCode=11` (**PRODUCTION — UNTOUCHED**)
- `com.careid.doctor.localtest` — `versionCode=1` (**LOCAL TEST — INSTALLED & LAUNCHED**)
- `com.careid.patient.localtest` — `versionCode=1` (**LOCAL TEST — INSTALLED & LAUNCHED**)
- `adb reverse`: `UsbFfs tcp:3001 tcp:3001` (**ACTIVE**)

Launch screenshots:
- `D:\careid\audit_reports\local_test_screenshots\doctor_localtest_launch.png` (`3,548,450` bytes)
- `D:\careid\audit_reports\local_test_screenshots\patient_localtest_launch.png` (`519,788` bytes)
- Web verification screenshot: `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\browser_evidence\1d7c407f-c7b7-4767-ae53-515a360de219\final_step_6.png`

---

## 3. SmartQueue AI Backend E2E Verification (`smartqueue_ai_full_e2e.mjs`)

All assertions passed against `http://localhost:3001/api/v1`:
1. **WINDOW_CREATED:** HTTP `201` (`slotId=0c4a3dd4-b244-4c12-9fa5-579c0c34e45f`)
2. **MANUAL_ORDER:** `[1, 2, 3]` (`mode=MANUAL`)
3. **OPTIMIZATION_PREVIEW:** HTTP `200` (`source=DETERMINISTIC_POLICY`, `confidenceMin=7`)
4. **AUTONOMOUS_ORDER:** `[{q:1, pos:1, locked:true}, {q:3, pos:2, locked:false}, {q:2, pos:3, locked:false}]`
5. **WALK_IN_CAPACITY:** `walkIn4=201`, `walkIn5Rejected=true` (`409 Conflict`)
6. **STALE_OPTIMIZATION_REJECTED:** `true` (`409 Conflict`)
7. **AUDIT_ACTIONS:** `AUTONOMOUS_REORDER`, `POLICY_UPDATED`, `POSITION_LOCKED`, `QUEUE_RECALCULATED`, `WALK_IN_ADDED`, `WINDOW_BOOKED`
8. **CLEANUP:** All synthetic `SMARTQUEUE_AI_FULL_E2E` rows cleanly removed.

---

## 4. Defects Found & Fixed During This Run

1. **Stale Web Docker Images:** `careid-integration-doctor-web` (created `2026-12-16`) and `careid-integration-admin-web` (created `2026-12-17`) predated the `2026-12-19` SmartQueue edits. Rebuilt both cleanly using `--no-deps` so `careid-integration-backend` remained untouched.
2. **Gradle Kotlin DSL `plugins {}` Dynamic Property Error:** `if (project.findProperty(...))` is disallowed inside the static `plugins {}` block. Resolved in both `build.gradle.kts` files by moving the conditional check after `plugins {}` using `apply(plugin = "com.google.gms.google-services")`.
3. **Safe Compose Rebuild Guard:** Avoided rebuilding `backend` during web rebuild (where `FINANCING_ENCRYPTION_KEY` was unset in the outer shell) by using `docker compose build doctor-web admin-web` + `up -d --no-deps`.

---

## 5. Verification Boundaries (Honest Status)

- **Verified:** All 5 component builds, local Docker runtime health, backend SmartQueue AI E2E suite (capacity, manual/autonomous ordering, lock preservation, walk-in guard, stale optimization `409`, audit logging), isolated side-by-side APK installation and clean launch on `0025565BN000479`, unauthenticated web rendering and API connectivity to `:3001`, and zero impact to production apps/backend.
- **Not Executed in This Turn:** Interactive authenticated UI tap-through inside the newly installed `com.careid.doctor.localtest` / `com.careid.patient.localtest` apps and authenticated Doctor/Admin web dashboard sessions (requires signing into local test accounts inside the fresh app/browser sessions).
