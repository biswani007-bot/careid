import math
from typing import List, Tuple

import numpy as np

from .schemas import (
    ConfidenceRange,
    DurationPredictionRequest,
    DurationPredictionResponse,
)

MODEL_VERSION = "baseline-v1.0.0"
MIN_VALID_MINUTES = 1.0
MAX_VALID_MINUTES = 180.0
MIN_EMPIRICAL_SAMPLES = 15

DEFAULT_CATEGORY_DURATION_MINUTES = {
    "GENERAL": 12,
    "FOLLOW_UP": 8,
    "COMPLEX": 20,
}

PROMOTION_STATUS = "ML_MODEL_NOT_PROMOTED — INSUFFICIENT_EVIDENCE"


def clean_observed_durations(raw_values: List[float]) -> Tuple[np.ndarray, int]:
    """
    Filters invalid, negative, NaN/Inf, out-of-range, and IQR-outlier durations.
    Returns (cleaned_array, dropped_count).
    """
    if not raw_values:
        return np.array([], dtype=float), 0

    bounded = [
        float(v)
        for v in raw_values
        if v is not None
        and math.isfinite(float(v))
        and MIN_VALID_MINUTES <= float(v) <= MAX_VALID_MINUTES
    ]
    dropped = len(raw_values) - len(bounded)
    if len(bounded) < 4:
        return np.array(bounded, dtype=float), dropped

    arr = np.array(bounded, dtype=float)
    q1, q3 = np.percentile(arr, [25, 75])
    iqr = q3 - q1
    if iqr <= 0:
        return arr, dropped

    low = max(MIN_VALID_MINUTES, q1 - 1.5 * iqr)
    high = min(MAX_VALID_MINUTES, q3 + 1.5 * iqr)
    filtered = arr[(arr >= low) & (arr <= high)]
    dropped += int(len(arr) - len(filtered))
    return filtered, dropped


def _baseline_minutes(req: DurationPredictionRequest) -> int:
    category = (req.visit_category or "GENERAL").strip().upper()
    if req.is_follow_up and category == "GENERAL":
        base = DEFAULT_CATEGORY_DURATION_MINUTES["FOLLOW_UP"]
    else:
        base = DEFAULT_CATEGORY_DURATION_MINUTES.get(category, 12)
    if req.scheduled_duration_minutes and category not in DEFAULT_CATEGORY_DURATION_MINUTES:
        base = int(req.scheduled_duration_minutes)
    # Mild bounded delay drift adjustment (never invents clinical severity)
    if req.recent_delay_minutes >= 20:
        base += 2
    return int(max(5, min(60, base)))


def predict_duration(req: DurationPredictionRequest) -> DurationPredictionResponse:
    cleaned, dropped = clean_observed_durations(req.historical_durations_minutes)
    sample_count = int(len(cleaned))

    if sample_count >= MIN_EMPIRICAL_SAMPLES:
        median = float(np.median(cleaned))
        p20 = float(np.percentile(cleaned, 20))
        p80 = float(np.percentile(cleaned, 80))
        predicted = int(max(5, min(120, round(median))))
        lower = int(max(3, min(predicted, math.floor(p20))))
        upper = int(max(predicted + 1, min(180, math.ceil(p80))))
        return DurationPredictionResponse(
            predictedDurationMinutes=predicted,
            confidenceRangeMinutes=ConfidenceRange(lower=lower, upper=upper),
            predictionSource="EMPIRICAL_STATISTICS",
            modelVersion=MODEL_VERSION,
            sampleCount=sample_count,
            dataQualityStatus="OK_EMPIRICAL_STATS",
            promotionStatus=PROMOTION_STATUS,
            explanation={
                "method": "median_with_p20_p80_interval",
                "category": (req.visit_category or "GENERAL").upper(),
                "outliersDropped": dropped,
                "minSamplesRequired": MIN_EMPIRICAL_SAMPLES,
            },
        )

    base = _baseline_minutes(req)
    lower = max(3, int(math.floor(base * 0.75)))
    upper = max(base + 2, int(math.ceil(base * 1.4)))
    return DurationPredictionResponse(
        predictedDurationMinutes=base,
        confidenceRangeMinutes=ConfidenceRange(lower=lower, upper=upper),
        predictionSource="DETERMINISTIC_BASELINE",
        modelVersion=MODEL_VERSION,
        sampleCount=sample_count,
        dataQualityStatus="INSUFFICIENT_HISTORICAL_DATA",
        promotionStatus=PROMOTION_STATUS,
        explanation={
            "method": "category_default_baseline",
            "category": (req.visit_category or "GENERAL").upper(),
            "outliersDropped": dropped,
            "minSamplesRequired": MIN_EMPIRICAL_SAMPLES,
        },
    )
