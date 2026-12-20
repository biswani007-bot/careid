from typing import Dict, List, Literal, Optional
from pydantic import BaseModel, ConfigDict, Field


class HistoricalSample(BaseModel):
    """Strictly pseudonymized, zero-PHI historical duration observation."""
    model_config = ConfigDict(extra="forbid")

    doctor_key: Optional[str] = Field(default=None, alias="doctorKey", max_length=64)
    visit_category: str = Field(default="GENERAL", alias="visitCategory", max_length=32)
    consultation_type: str = Field(default="IN_PERSON", alias="consultationType", max_length=32)
    is_follow_up: bool = Field(default=False, alias="isFollowUp")
    hour_of_day: Optional[int] = Field(default=None, alias="hourOfDay", ge=0, le=23)
    observed_duration_minutes: float = Field(alias="observedDurationMinutes")
    observed_at_epoch: Optional[int] = Field(default=None, alias="observedAtEpoch")


class DurationPredictionRequest(BaseModel):
    """Operational-only prediction request. Extra/PHI fields are strictly rejected."""
    model_config = ConfigDict(extra="forbid", populate_by_name=True)

    doctor_key: Optional[str] = Field(default=None, alias="doctorKey", max_length=64)
    visit_category: str = Field(default="GENERAL", alias="visitCategory", max_length=32)
    consultation_type: str = Field(default="IN_PERSON", alias="consultationType", max_length=32)
    is_follow_up: bool = Field(default=False, alias="isFollowUp")
    hour_of_day: Optional[int] = Field(default=None, alias="hourOfDay", ge=0, le=23)
    recent_delay_minutes: int = Field(default=0, alias="recentDelayMinutes", ge=0, le=240)
    scheduled_duration_minutes: Optional[int] = Field(
        default=None, alias="scheduledDurationMinutes", ge=1, le=180
    )
    historical_durations_minutes: List[float] = Field(
        default_factory=list, alias="historicalDurationsMinutes", max_length=500
    )


class ConfidenceRange(BaseModel):
    lower: int
    upper: int


class DurationPredictionResponse(BaseModel):
    predictedDurationMinutes: int
    confidenceRangeMinutes: ConfidenceRange
    predictionSource: Literal["DETERMINISTIC_BASELINE", "EMPIRICAL_STATISTICS", "ML_MODEL"]
    modelVersion: str
    sampleCount: int
    dataQualityStatus: Literal[
        "INSUFFICIENT_HISTORICAL_DATA",
        "OK_EMPIRICAL_STATS",
        "OK_ML_PROMOTED",
    ]
    promotionStatus: str
    explanation: Dict[str, object]
