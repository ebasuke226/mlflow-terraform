from fastapi import FastAPI
from pydantic import BaseModel
import os, pandas as pd, mlflow

# MLflow接続とモデルURI（Productionステージを読む想定）
MLFLOW_TRACKING_URI = os.getenv("MLFLOW_TRACKING_URI", "http://mlflow:5010")
MODEL_URI          = os.getenv("MODEL_URI", "models:/CaliforniaHousingModel/Production")
mlflow.set_tracking_uri(MLFLOW_TRACKING_URI)
model = mlflow.pyfunc.load_model(MODEL_URI)

class InputData(BaseModel):
    MedInc: float
    HouseAge: float
    AveRooms: float
    AveBedrms: float
    Population: float
    AveOccup: float
    Latitude: float
    Longitude: float

app = FastAPI()

@app.post("/predict")
def predict(data: InputData):
    df = pd.DataFrame([data.dict()])
    pred = model.predict(df)
    return {"prediction": pred.tolist()}
