from unittest.mock import Mock

import pytest
from fastapi.testclient import TestClient

from main import app

client = TestClient(app)


def test_health_endpoint():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "healthy"}


@pytest.mark.parametrize("params", [
    {},
    {"text": ""},
    {"text": "   "},
    {"text": "a" * 2001},
])
def test_invalid_input(params):
    response = client.post("/analyze", params=params)
    assert response.status_code == 422


@pytest.mark.parametrize(
    "text,label,confidence",
    [
        ("I love this project!", "POSITIVE", 0.99),
        ("This is terrible.", "NEGATIVE", 0.98),
    ],
)
def test_successful_analysis(
    monkeypatch, text, label, confidence
):
    mock_classifier = Mock(
        return_value=(label, confidence)
    )

    monkeypatch.setattr(
        "main.classify_text", mock_classifier
    )

    response = client.post(
        "/analyze", params={"text": text}
    )

    assert response.status_code == 200
    assert response.json()["status"] == "success"
    assert response.json()["sentiment"] == label
    assert response.json()["confidence"] == confidence

    mock_classifier.assert_called_once_with(text)


def test_model_failure(monkeypatch):
    monkeypatch.setattr(
        "main.classify_text",
        Mock(side_effect=RuntimeError("Model unavailable")),
    )

    response = client.post(
        "/analyze", params={"text": "Hello"}
    )

    assert response.status_code == 503
    assert response.json()["detail"] == (
        "AI inference service unavailable."
    )
