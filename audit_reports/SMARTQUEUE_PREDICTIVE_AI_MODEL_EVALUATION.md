# CareID SmartQueue AI — Phase 4 Model Evaluation Report

**Date:** 2026-12-19  
**Promotion Decision:** **`ML_MODEL_NOT_PROMOTED — INSUFFICIENT_EVIDENCE`**

## 1. Real Historical Data Audit (`careid_integration_db`)

| Metric | Count |
|---|---|
| Total appointments | `120` |
| `COMPLETED` appointments | `10` |
| `consultation_start_at` populated | `0` |
| `consultation_end_at` populated | `0` |
| Valid observed durations (`1 <= min <= 180`) | **`0`** |
| Distinct `visit_category` values | `1` (`GENERAL`) |

## 2. Evaluator Output (`docker exec careid-integration-smartqueue-ai python /app/scripts/evaluate_models.py`)

```json
{
  "totalRawRows": 0,
  "validSampleCount": 0,
  "minRequiredForEvaluation": 30,
  "promotionStatus": "ML_MODEL_NOT_PROMOTED — INSUFFICIENT_EVIDENCE",
  "selectedModel": "DETERMINISTIC_BASELINE",
  "metrics": null,
  "reason": "Only 0 valid observed consultation durations available; minimum 30 required for chronological evaluation."
}
```

## 3. Baseline vs. ML Model Policy

- **Selected Production-Safe Mode:** `DETERMINISTIC_BASELINE` (`baseline-v1.0.0`)
  - `GENERAL`: `12 min` (`9–17 min`)
  - `FOLLOW_UP`: `8 min` (`6–12 min`)
  - `COMPLEX`: `20 min` (`15–28 min`)
  - Bounded drift: `+2 min` when `recentDelayMinutes >= 20`
- **Empirical Mode (`EMPIRICAL_STATISTICS`):** Automatically activates once `>= 15` clean observed samples are provided (median with P20–P80 interval after IQR outlier removal).
- **ML Promotion Gate (`ML_MODEL`):** Disabled until `>= 30` real chronologically ordered observations exist AND Ridge Regression beats the median baseline MAE by `>= 0.5 min` on the future 20% holdout split.
- **No fabricated training data was used.**
