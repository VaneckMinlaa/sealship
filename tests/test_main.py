from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_version_uses_commit(monkeypatch):
    monkeypatch.setenv("APP_COMMIT", "abc123")
    assert client.get("/version").json() == {"commit": "abc123"}


def test_version_defaults_to_dev(monkeypatch):
    monkeypatch.delenv("APP_COMMIT", raising=False)
    assert client.get("/version").json() == {"commit": "dev"}
