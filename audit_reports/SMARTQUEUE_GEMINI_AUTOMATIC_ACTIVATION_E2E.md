# CareID SmartQueue AI — Automatic Activation E2E Evidence

**Date:** 2026-12-19  
**Environment:** Local Docker Integration (`careid-integration-backend`, `careid-integration-postgres`)

## 1. Zero-Intervention Live Startup Sweep (Real Data)
Without calling any manual evaluation endpoint:
- Log: `GeminiEvaluationWorker started (workerId=b79ed0d24fb5-1-8fcff199, intervalMin=60)`
- Discovered and evaluated all **3** real `COMPLETED` doctor+category scopes:
  - `8b7ba54e16efd7fe:GENERAL` → `DETERMINISTIC_BASELINE`, `GEMINI_READY_AWAITING_VALIDATION_DATA`, `valid_sample_count=0`, `evaluation_version=1`, `lease_released=t`
  - `279f0e309c65af26:GENERAL` → same
  - `37cab96b791e1da2:GENERAL` → same
- Wrote **3** immutable `smartqueue_prediction_audits` records (`EVALUATION_RETAINED_BASELINE`).

## 2. Live Monitoring API (`GET /api/v1/queue/prediction-metrics`)
Returned HTTP `200`:
- `activeMode: "DETERMINISTIC_BASELINE"`
- `lifecycleStatus: "GEMINI_READY_AWAITING_VALIDATION_DATA"`
- `validSampleCount: 0`, `minimumRequiredSamples: 30`
- `lastEvaluationAt: "2026-12-19T17:33:45.035Z"`
- `nextEvaluationAt: "2026-12-19T18:33:45.035Z"`
- `workerHealthy: true`, `autoEvaluationEnabled: true`, `persistedScopesCount: 3`
- `modelConfigured: "gemini-3.5-flash-lite"`, `apiKeyConfigured: true` (**zero API key exposed**)

## 3. Unit-Tested Scenarios (`46/46` Jest PASS)
- **Scenario A (Insufficient Data):** `DETERMINISTIC_BASELINE` retained, `GEMINI_READY_AWAITING_VALIDATION_DATA`.
- **Scenario B (Eligible Data, Mocked Gemini):** Chronological gate passed → `GEMINI_ACTIVE`, cache deduplication `cacheHit=true`.
- **Scenario C (Accuracy/Rate-Limit Failure):** `429` rejected activation → retained `EMPIRICAL_STATISTICS`.
- **Scenario D (Automatic Rollback):** 3 degraded outcomes (`rollingMAE=22.33`) → atomic rollback to `EMPIRICAL_STATISTICS`, `ROLLBACK_COOLDOWN`, immutable `GEMINI_AUTO_ROLLBACK` audit event.
- **Scenario E (Multi-Instance & Lease Safety):** Duplicate worker blocked (`LEASE_HELD_BY_OTHER_WORKER`), stale worker fenced (`STALE_WORKER_FENCED`).
