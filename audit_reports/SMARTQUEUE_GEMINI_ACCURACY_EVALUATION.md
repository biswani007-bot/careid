# CareID SmartQueue AI — Gemini Accuracy Evaluation Report

**Date:** 2026-12-19  
**Lifecycle Status:** **`GEMINI_READY_AWAITING_VALIDATION_DATA`**

## 1. Real Historical Data Audit (`careid_integration_db`)

| Metric | Observed Count |
|---|---|
| Total appointments | `120` |
| `COMPLETED` appointments | `10` |
| Valid observed durations (`consultation_start_at` + `consultation_end_at`, `1–180m`) | **`0`** |
| Minimum empirical threshold | `15` |
| Minimum Gemini evaluation threshold | `30` |

## 2. Live Evaluation Result (`POST /api/v1/queue/sessions/:slotId/prediction-evaluate`)

```json
{
  "scopeKey": "3a8de4a358f2ec9a:GENERAL",
  "sampleCount": 0,
  "trainCount": 0,
  "testCount": 0,
  "baselineMae": null,
  "empiricalMae": null,
  "geminiMae": null,
  "intervalCoverage": null,
  "invalidResponseRate": 0,
  "timeoutRate": 0,
  "apiFailureRate": 0,
  "gatePassed": false,
  "activatedMode": "DETERMINISTIC_BASELINE",
  "lifecycleStatus": "GEMINI_READY_AWAITING_VALIDATION_DATA",
  "reason": "Only 0 valid samples; minimum 30 required for Gemini chronological evaluation."
}
```

## 3. Unit-Tested Synthetic Gate Verification (Mocked Gemini, NOT Real-World Accuracy)
- **Activation Gate Pass Test:** Mocked 32 samples (`20m`), baseline `12m` (`MAE=8m`) vs mocked Gemini `20m` (`MAE=0m`) → `gatePassed: true`, `activatedMode: "GEMINI"`, `lifecycleStatus: "GEMINI_ACTIVE"`.
- **Automatic Rollback Test:** 3 degraded actuals (`40m`, `42m`, `45m` vs predicted `20m`) → `rollingMAE=22.33` → `rolledBack: true`, reverted to `EMPIRICAL_STATISTICS`.
- **Rate-Limit (`429`) Reject Test:** `gatePassed: false`, retained `EMPIRICAL_STATISTICS`.
- **No fabricated real-world accuracy claims were made.**
