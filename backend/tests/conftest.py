import os
import sys
from pathlib import Path

# Configure the app for tests BEFORE it is imported: in-memory SQLite, no LLM key.
os.environ["DATABASE_URL"] = "sqlite://"
os.environ["JWT_SECRET"] = "test-secret-not-for-production"
os.environ["LLM_API_KEY"] = ""
os.environ["ADMIN_EMAIL"] = "admin@test.local"
os.environ["ADMIN_PASSWORD"] = "AdminPass#123"
os.environ["APP_ENV"] = "development"
os.environ["SEED_DEMO"] = "false"

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402

from app.database import Base, engine  # noqa: E402
from app.main import app  # noqa: E402


@pytest.fixture()
def client():
    Base.metadata.drop_all(bind=engine)
    with TestClient(app) as c:  # runs lifespan: creates tables + seeds apartment/admin
        yield c


def auth(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


def register(client, **overrides):
    body = {
        "name": "Test Resident",
        "email": "resident@test.local",
        "phone": "9876543210",
        "password": "Password123",
        "role": "resident",
        "flat_number": "B-202",
    }
    body.update(overrides)
    r = client.post("/api/auth/register", json=body)
    return r


@pytest.fixture()
def resident(client):
    r = register(client)
    assert r.status_code == 201, r.text
    return r.json()["access_token"]


@pytest.fixture()
def provider(client):
    r = register(
        client,
        name="Plumber Pete",
        email="pete@test.local",
        phone="9123456780",
        role="provider",
        flat_number=None,
        category="plumbing",
        description="All plumbing",
    )
    assert r.status_code == 201, r.text
    return r.json()["access_token"]


@pytest.fixture()
def admin(client):
    r = client.post("/api/auth/login", json={"email": "admin@test.local", "password": "AdminPass#123"})
    assert r.status_code == 200, r.text
    return r.json()["access_token"]
