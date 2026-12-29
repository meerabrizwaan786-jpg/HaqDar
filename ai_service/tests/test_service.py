import os
import sys
from pathlib import Path

os.environ["AI_SERVICE_KEY"] = "test-key"
os.environ.pop("GEMINI_API_KEY", None)
sys.path.insert(0, str(Path(__file__).parents[1]))
from fastapi.testclient import TestClient  # noqa: E402
from main import app  # noqa: E402

client = TestClient(app)
KEY = {"x-api-key": "test-key"}


def test_key_is_required():
    assert client.post("/categorize", json={"text": "x"}).status_code == 401
    assert client.get("/health").json()["ok"]


def test_categories():
    cases = {"City pharmacy medicine bill": "Medical Assistance", "grocery ration flour": "Food & Grocery",
             "notebooks and pencils for school": "Education", "new hand pump": "Clean Water"}
    for text, expected in cases.items():
        assert client.post("/categorize", json={"text": text}, headers=KEY).json()["category"] == expected


def test_anomaly():
    history = [5000, 5200, 4800, 6100, 5500, 4900, 5300, 5800, 6000, 5100, 4700, 5600]
    ask = lambda a: client.post("/anomaly", json={"amount": a, "history": history}, headers=KEY).json()["unusual"]
    assert ask(60000) and not ask(5400) and not ask(500)


def test_phrase_without_model_returns_the_facts():
    assert client.post("/phrase", json={"question": "q", "facts": "Rs. 5"}, headers=KEY).json() == {"text": "Rs. 5"}
