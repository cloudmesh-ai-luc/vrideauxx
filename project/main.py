import logging
import os
from functools import lru_cache
from pathlib import Path

from fastapi import FastAPI, HTTPException, Query

app = FastAPI(
    title="AI Microservice",
    description="Secure AI-Powered DevSecOps Pipeline Project",
    version="1.0.0",
)

logger = logging.getLogger(__name__)

MODEL = "distilbert/distilbert-base-uncased-finetuned-sst-2-english"
LABELS = ["NEGATIVE", "POSITIVE"]


@lru_cache(maxsize=1)
def load_model():
    import onnxruntime as ort
    from tokenizers import Tokenizer

    model_dir = Path(os.getenv("MODEL_DIR", "/opt/model"))

    tokenizer = Tokenizer.from_file(
        str(model_dir / "tokenizer.json")
    )
    tokenizer.enable_truncation(max_length=512)

    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    options.inter_op_num_threads = 1

    session = ort.InferenceSession(
        str(model_dir / "model.onnx"),
        sess_options=options,
        providers=["CPUExecutionProvider"],
    )

    return tokenizer, session


def classify_text(text):
    import numpy as np

    tokenizer, session = load_model()
    encoded = tokenizer.encode(text)

    inputs = {
        "input_ids": np.array(
            [encoded.ids], dtype=np.int64
        ),
        "attention_mask": np.array(
            [encoded.attention_mask], dtype=np.int64
        ),
    }

    logits = session.run(None, inputs)[0][0]
    scores = np.exp(logits - np.max(logits))
    probabilities = scores / scores.sum()

    index = int(np.argmax(probabilities))

    return LABELS[index], round(
        float(probabilities[index]), 4
    )


@app.get("/health")
def health_check():
    return {"status": "healthy"}


@app.post("/analyze")
def analyze_text(
    text: str = Query(..., min_length=1, max_length=2000)
):
    if not text.strip():
        raise HTTPException(
            status_code=422,
            detail="Text must not be blank.",
        )

    try:
        sentiment, confidence = classify_text(text)

    # API boundary: convert unexpected inference failures to a safe response.
    except Exception as exc:  # noqa: BLE001
        logger.error(
            "Inference failed: %s", type(exc).__name__
        )
        raise HTTPException(
            status_code=503,
            detail="AI inference service unavailable.",
        ) from None

    return {
        "status": "success",
        "model": MODEL,
        "sentiment": sentiment,
        "confidence": confidence,
    }
