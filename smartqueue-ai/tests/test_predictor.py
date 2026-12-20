from fastapi.testclient import TestClient

from app.main import app
from app.predictor import clean_observed_durations

client = TestClient(app)


def test_health_endpoint():
    res = client.get("/health")
    assert res.status_code == 200
    body = res.json()
    assert body["status"] == "ok"
    assert body["service"] == "smartqueue-ai"
    assert "ML_MODEL_NOT_PROMOTED" in body["promotionStatus"]


def test_baseline_when_insufficient_data():
    res = client.post(
        "/v1/predict-duration",
        json={"visitCategory": "GENERAL", "historicalDurationsMinutes": []},
    )
    assert res.status_code == 200
    body = res.json()
    assert body["predictionSource"] == "DETERMINISTIC_BASELINE"
    assert body["dataQualityStatus"] == "INSUFFICIENT_HISTORICAL_DATA"
    assert body["predictedDurationMinutes"] == 12
    assert body["confidenceRangeMinutes"]["lower"] < body["predictedDurationMinutes"]
    assert body["confidenceRangeMinutes"]["upper"] > body["predictedDurationMinutes"]


def test_empirical_stats_when_sufficient_clean_samples():
    samples = [14, 15, 15, 16, 16, 17, 15, 16, 18, 15, 14, 16, 15, 16, 17, 15, 240, -5, 0]
    res = client.post(
        "/v1/predict-duration",
        json={"visitCategory": "GENERAL", "historicalDurationsMinutes": samples},
    )
    assert res.status_code == 200
    body = res.json()
    assert body["predictionSource"] == "EMPIRICAL_STATISTICS"
    assert body["dataQualityStatus"] == "OK_EMPIRICAL_STATS"
    assert 14 <= body["predictedDurationMinutes"] <= 17
    assert body["explanation"]["outliersDropped"] >= 3


def test_rejects_phi_extra_fields():
    res = client.post(
        "/v1/predict-duration",
        json={
            "visitCategory": "GENERAL",
            "patientName": "Jane Doe",
        },
    )
    assert res.status_code == 422


def test_follow_up_baseline():
    res = client.post(
        "/v1/predict-duration",
        json={"visitCategory": "GENERAL", "isFollowUp": True},
    )
    assert res.status_code == 200
    assert res.json()["predictedDurationMinutes"] == 8


def test_clean_observed_durations_filters_invalid():
    cleaned, dropped = clean_observed_durations([-10, 0, float("nan"), float("inf"), 15, 16, 17, 16, 300])
    assert len(cleaned) == 4
    assert dropped == 5
