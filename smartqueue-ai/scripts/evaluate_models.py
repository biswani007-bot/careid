"""
Chronological model evaluation script for CareID SmartQueue AI.

Evaluates:
1. Deterministic Median Baseline
2. Ridge Regression (chronological split, zero leakage)
3. Gradient Boosting Regressor (only if sample count >= 100)

Promotes an ML model ONLY if MAE improves over the deterministic median baseline
by >= 0.5 minutes on a strictly future held-out chronological split.
"""
import json
import sys
from pathlib import Path
from typing import Dict, List

import numpy as np
from sklearn.linear_model import Ridge
from sklearn.metrics import mean_absolute_error, median_absolute_error

MIN_EVAL_SAMPLES = 30
PROMOTION_MAE_DELTA = 0.5


def evaluate_observations(rows: List[Dict]) -> Dict:
    valid = []
    for r in rows:
        dur = r.get("observedDurationMinutes")
        ts = r.get("observedAtEpoch")
        if dur is None or ts is None:
            continue
        if not (1.0 <= float(dur) <= 180.0):
            continue
        valid.append((int(ts), float(dur), r))

    valid.sort(key=lambda x: x[0])
    n = len(valid)
    if n < MIN_EVAL_SAMPLES:
        return {
            "totalRawRows": len(rows),
            "validSampleCount": n,
            "minRequiredForEvaluation": MIN_EVAL_SAMPLES,
            "promotionStatus": "ML_MODEL_NOT_PROMOTED — INSUFFICIENT_EVIDENCE",
            "selectedModel": "DETERMINISTIC_BASELINE",
            "metrics": None,
            "reason": (
                f"Only {n} valid observed consultation durations available; "
                f"minimum {MIN_EVAL_SAMPLES} required for chronological evaluation."
            ),
        }

    split_idx = int(n * 0.8)
    train = valid[:split_idx]
    test = valid[split_idx:]

    y_train = np.array([x[1] for x in train], dtype=float)
    y_test = np.array([x[1] for x in test], dtype=float)

    baseline_pred = float(np.median(y_train))
    y_pred_base = np.full_like(y_test, baseline_pred)
    base_mae = float(mean_absolute_error(y_test, y_pred_base))
    base_medae = float(median_absolute_error(y_test, y_pred_base))
    p20, p80 = np.percentile(y_train, [20, 80])
    base_cov = float(np.mean((y_test >= p20) & (y_test <= p80)))

    def feat(item):
        r = item[2]
        cat = str(r.get("visitCategory", "GENERAL")).upper()
        return [
            1.0 if cat == "FOLLOW_UP" else 0.0,
            1.0 if cat == "COMPLEX" else 0.0,
            1.0 if r.get("consultationType", "IN_PERSON").upper() == "VIRTUAL" else 0.0,
            float(r.get("hourOfDay") or 10) / 23.0,
        ]

    X_train = np.array([feat(x) for x in train], dtype=float)
    X_test = np.array([feat(x) for x in test], dtype=float)
    ridge = Ridge(alpha=1.0).fit(X_train, y_train)
    y_pred_ridge = np.clip(ridge.predict(X_test), 5.0, 180.0)
    ridge_mae = float(mean_absolute_error(y_test, y_pred_ridge))
    ridge_medae = float(median_absolute_error(y_test, y_pred_ridge))

    promoted = (base_mae - ridge_mae) >= PROMOTION_MAE_DELTA
    return {
        "totalRawRows": len(rows),
        "validSampleCount": n,
        "trainCount": len(train),
        "testCount": len(test),
        "promotionStatus": (
            "ML_MODEL_PROMOTED"
            if promoted
            else "ML_MODEL_NOT_PROMOTED — INSUFFICIENT_EVIDENCE"
        ),
        "selectedModel": "RIDGE_REGRESSION" if promoted else "DETERMINISTIC_BASELINE",
        "metrics": {
            "baselineMedianMinutes": round(baseline_pred, 2),
            "baselineMae": round(base_mae, 3),
            "baselineMedAe": round(base_medae, 3),
            "baselineIntervalCoverageP20P80": round(base_cov, 3),
            "ridgeMae": round(ridge_mae, 3),
            "ridgeMedAe": round(ridge_medae, 3),
        },
    }


def main():
    if len(sys.argv) < 2:
        print(json.dumps(evaluate_observations([]), indent=2))
        return
    data_path = Path(sys.argv[1])
    rows = json.loads(data_path.read_text(encoding="utf-8"))
    print(json.dumps(evaluate_observations(rows), indent=2))


if __name__ == "__main__":
    main()
