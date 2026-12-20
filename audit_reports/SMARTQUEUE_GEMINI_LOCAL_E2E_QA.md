# CareID SmartQueue AI — Gemini Lifecycle Local E2E QA Report

**Date:** 2026-12-19  
**Environment:** Local Docker Stack (`backend:3001`, `doctor-web:5173`, `admin-web:5174`, `postgres:5433`, `clamav`) — **no Python container running**

## 1. Automated Jest Test Results
- `npx jest` across 5 schedule/AI suites: **5/5 suites, 40/40 tests PASSED (`19.03s`)**
  - `gemini-duration-prediction.service.spec.ts` (**PASS**)
  - `duration-prediction.client.spec.ts` (**PASS**)
  - `schedule.service.spec.ts` (**PASS**)
  - `queue-engine.service.spec.ts` (**PASS**)
  - `manual-slot-management.spec.ts` (**PASS**)

## 2. Live Local E2E (`verify_gemini_lifecycle_e2e.mjs`)

| Check | Status | Evidence |
|---|---|---|
| `GET /queue/prediction-metrics` | **PASS** | HTTP `200`, `modelConfigured: "gemini-3.5-flash-lite"`, `apiKeyConfigured: true`, `circuitOpen: false`, zero key exposed |
| Create window & book patient | **PASS** | HTTP `201`/`201`, `queueNumber=1` |
| `GET /prediction-status` (call 1) | **PASS** | HTTP `200`, `DETERMINISTIC_BASELINE`, `GEMINI_READY_AWAITING_VALIDATION_DATA`, `sampleCount=0`, `cacheHit=false` |
| `GET /prediction-status` (call 2) | **PASS** | `cacheHit=true` (deduplication verified) |
| `POST /prediction-evaluate` | **PASS** | HTTP `200`, `gatePassed=false`, `activatedMode="DETERMINISTIC_BASELINE"`, `GEMINI_READY_AWAITING_VALIDATION_DATA` |
| `start` → `complete` timestamps | **PASS** | HTTP `200`/`200`, DB `consultation_start_at` & `consultation_end_at` both non-null |
| Patient role authorization | **PASS** | HTTP `403 Forbidden` |
| Synthetic test cleanup | **PASS** | Removed `queue_audit_events`, `appointments`, `generated_slots` for synthetic slot |

## 3. Verification Boundaries
- **Not Rebuilt in This Turn:** Flutter APKs and Web containers were not rebuilt because only NestJS backend endpoints changed (response contract remained backward-compatible with `live_queue_screen.dart`).
- **Real-world Gemini Accuracy:** Awaits `>= 30` real completed consultations with populated `consultation_start_at`/`consultation_end_at`.
