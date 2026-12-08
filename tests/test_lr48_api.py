import os
import ssl

import httpx
import pytest


@pytest.fixture
def client():
    url = os.environ.get("CLOUDAPP_URL")
    ca = os.environ.get("CLOUDAPP_CA")
    if not url and not ca:
        pytest.skip("Set CLOUDAPP_URL and CLOUDAPP_CA for live HTTPS tests")
    assert url and url.startswith("https://"), "HTTPS URL required"
    assert ca, "CA certificate path required"
    context = ssl.create_default_context(cafile=ca)
    with httpx.Client(
        base_url=url, verify=context, timeout=10,
        trust_env=False, follow_redirects=False,
    ) as c:
        yield c


def test_tc001_status(client):
    response = client.get("/status")
    assert response.status_code == 200
    assert response.json()["status"] == "ok"
    assert response.json()["service"] == "Cloud Application"


def test_tc002_https(client):
    response = client.get("/status")
    assert response.url.scheme == "https"
    assert response.status_code == 200


def test_tc003_docs(client):
    response = client.get("/docs")
    assert response.status_code == 200
    assert "text/html" in response.headers["content-type"]
    assert "swagger-ui" in response.text.lower()


def test_tc003_openapi(client):
    response = client.get("/openapi.json")
    assert response.status_code == 200
    schema = response.json()
    assert "openapi" in schema
    assert "/status" in schema["paths"]
    assert "/auth/me" in schema["paths"]


def test_tc008_unauthenticated(client):
    response = client.get("/auth/me")
    assert response.status_code == 401
    assert response.json()["detail"] == "Authentication required"
