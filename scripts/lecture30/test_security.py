import os
import ssl

import httpx


def test_ca_auth_01_requires_token():
    """Check the unauthenticated response on the designated teaching stand."""
    address = os.getenv("CLOUDAPP_TEST_URL", "http://127.0.0.1:8080")
    ca_file = os.getenv("CLOUDAPP_TEST_CA")
    verify = ssl.create_default_context(cafile=ca_file)
    with httpx.Client(base_url=address, verify=verify, timeout=5, trust_env=False) as client:
        response = client.get("/auth/me")

    assert response.status_code == 401
    assert response.headers.get("WWW-Authenticate") == "Bearer"
    assert response.json() == {"detail": "Authentication required"}
