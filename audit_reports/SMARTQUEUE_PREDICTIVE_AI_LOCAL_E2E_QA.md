# CareID SmartQueue AI — Phase 4 Local E2E QA Report

**Date:** 2026-12-19  
**Environment:** Local Docker Stack (`:3001`, `:8008`, `:5173`, `:5174`, `:5433`)  
**Production Impact:** **NONE**

## 1. Automated Unit & Integration Tests

| Suite | Status | Result |
|---|---|---|
| FastAPI `python -m pytest -v` | **PASS** | `6/6` passed (`0.65s`): health, baseline, empirical stats, PHI `422` rejection, follow-up baseline, invalid/NaN/Inf outlier cleaning |
| NestJS Jest (`schedule` + `duration-prediction.client`) | **PASS** | `4/4` suites, `34/34` tests passed (`duration-prediction.client.spec.ts`, `schedule.service.spec.ts`, `queue-engine.service.spec.ts`, `manual-slot-management.spec.ts`) |
| Flutter `analyze live_queue_screen.dart` | **PASS** | `No issues found!` (`11.9s`) |

## 2. Live Service-to-Service E2E (`verify_phase4_ai_e2e.mjs`)

| Step | Status | Evidence |
|---|---|---|
| `smartqueue-ai` health (`:8008/health`) | **PASS** | HTTP `200`, `status: "ok"`, `modelVersion: "baseline-v1.0.0"`, `ML_MODEL_NOT_PROMOTED — INSUFFICIENT_EVIDENCE` |
| PHI Rejection (`patientName` field) | **PASS** | HTTP `422 Unprocessable Entity` |
| Create Consultation Window | **PASS** | HTTP `201` (`slotId=dd56dae2-b2dc-4ee8-b16a-cc6ef0e44204`) |
| Patient books window | **PASS** | HTTP `201`, `queueNumber=1` |
| NestJS → FastAPI `/prediction-status` | **PASS** | HTTP `200`, `predictedDurationMinutes=12`, `confidenceRangeMinutes={lower:9, upper:17}`, `predictionSource="DETERMINISTIC_BASELINE"` |
| Record delay (`+25m`) & re-predict | **PASS** | HTTP `200`, `predictedDurationMinutes=14`, `predictionSource="DETERMINISTIC_BASELINE"` |
| Patient role authorization check | **PASS** | HTTP `403 Forbidden` |
| Queue audit events recorded | **PASS** | `['DELAY_UPDATED', 'QUEUE_RECALCULATED', 'WINDOW_BOOKED']` |
| Synthetic cleanup | **PASS** | Deleted `4` `queue_audit_events`, `1` `appointment`, `1` `generated_slot` |

## 3. Running Local Containers
- `careid-integration-smartqueue-ai` (`127.0.0.1:8008->8000/tcp`) — **healthy**
- `careid-integration-backend` (`127.0.0.1:3001->3000/tcp`) — **healthy**
- `careid-integration-doctor-web` (`127.0.0.1:5173->80/tcp`) — **healthy**
- `careid-integration-admin-web` (`127.0.0.1:5174->80/tcp`) — **healthy**
- `careid-integration-postgres` (`127.0.0.1:5433->5432/tcp`) — **healthy**
- `careid-integration-clamav` — **healthy**

## 4. Verification Boundaries
- **Not Rebuilt in This Turn:** Fresh APKs after the 8-line optional prediction subtitle in `live_queue_screen.dart` were not rebuilt/reinstalled on `0025565BN000479` (no breaking API change; `flutter analyze` passed).
- **Real ML Promotion:** Blocked honestly on `0` valid observed consultation duration timestamps in DB.
