from fastapi import FastAPI

from .predictor import MODEL_VERSION, PROMOTION_STATUS, predict_duration
from .schemas import DurationPredictionRequest, DurationPredictionResponse

app = FastAPI(
    title="CareID SmartQueue Predictive Duration Service",
    version=MODEL_VERSION,
    docs_url="/docs",
)


@app.get("/health")
def health():
    return {
        "status": "ok",
        "service": "smartqueue-ai",
        "modelVersion": MODEL_VERSION,
        "promotionStatus": PROMOTION_STATUS,
    }


@app.post("/v1/predict-duration", response_model=DurationPredictionResponse)
def predict_duration_endpoint(req: DurationPredictionRequest):
    return predict_duration(req)
