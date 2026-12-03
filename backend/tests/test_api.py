"""End-to-end ASGI verification tests for CosmeticXAI FastAPI endpoints."""

from __future__ import annotations

import asyncio
import json
import os
import pathlib
import sys
import time
import uuid
from typing import Any, Dict, Optional, Tuple

BACKEND_DIR = pathlib.Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from api.main import app, state


async def asgi_request(
    method: str,
    path: str,
    query_string: str = "",
    json_body: Optional[Dict[str, Any]] = None,
    auth_token: Optional[str] = None,
    extra_headers: Optional[Dict[str, str]] = None,
) -> Tuple[int, Dict[str, Any]]:
    """Invoke the FastAPI ASGI app directly in-process without TCP sockets."""
    body_bytes = json.dumps(json_body).encode("utf-8") if json_body is not None else b""
    headers = [(b"host", b"testserver")]
    if json_body is not None:
        headers.append((b"content-type", b"application/json"))
        headers.append((b"content-length", str(len(body_bytes)).encode("ascii")))
    if auth_token:
        headers.append((b"authorization", f"Bearer {auth_token}".encode("ascii")))
    if extra_headers:
        for k, v in extra_headers.items():
            headers.append((k.lower().encode("ascii"), v.encode("ascii")))

    scope = {
        "type": "http",
        "asgi": {"version": "3.0"},
        "http_version": "1.1",
        "method": method.upper(),
        "scheme": "http",
        "path": path,
        "raw_path": path.encode("ascii"),
        "query_string": query_string.encode("ascii"),
        "headers": headers,
        "client": ("127.0.0.1", 12345),
        "server": ("testserver", 80),
    }

    sent_request = False
    status_code = 500
    response_chunks = []
    done_event = asyncio.Event()

    async def receive() -> Dict[str, Any]:
        nonlocal sent_request
        if not sent_request:
            sent_request = True
            return {"type": "http.request", "body": body_bytes, "more_body": False}
        await done_event.wait()
        return {"type": "http.disconnect"}

    async def send(message: Dict[str, Any]) -> None:
        nonlocal status_code
        if message["type"] == "http.response.start":
            status_code = message["status"]
        elif message["type"] == "http.response.body":
            response_chunks.append(message.get("body", b""))
            if not message.get("more_body", False):
                done_event.set()

    await app(scope, receive, send)
    raw = b"".join(response_chunks)
    try:
        payload = json.loads(raw.decode("utf-8"))
    except Exception:
        payload = {"_raw_text": raw.decode("utf-8", errors="replace")}
    return status_code, payload


async def main() -> None:
    t_load = time.time()
    state.load()
    print(f"Loaded {len(state.bundles)} models in {time.time() - t_load:.2f}s")

    st, health = await asgi_request("GET", "/api/v1/health")
    print("HEALTH:", st, health)
    assert st == 200
    assert health["status"] == "healthy"
    assert health["models_loaded"] == 12
    assert health["cosing_entries_count"] == 24074
    assert health["products_count"] >= 23000

    # Catalog search (23k products)
    st, prod_res = await asgi_request(
        "GET", "/api/v1/products/search", query_string="q=nivea&limit=5"
    )
    print("PRODUCTS SEARCH:", st, prod_res["total_returned"])
    assert st == 200 and prod_res["total_returned"] > 0

    # Auth: Reject weak password, then Register + Login by Email + Profile Update
    uid = uuid.uuid4().hex[:8]
    uname = f"test_{uid}"
    uemail = f"{uname}@example.com"
    st_weak, err_weak = await asgi_request(
        "POST",
        "/api/v1/auth/register",
        json_body={
            "username": uname,
            "email": uemail,
            "password": "weak",
            "full_name": "Test User",
        },
    )
    assert st_weak == 400 and err_weak["error_code"] == "PASSWORD_WEAK"

    st, reg = await asgi_request(
        "POST",
        "/api/v1/auth/register",
        json_body={
            "username": uname,
            "email": uemail,
            "password": "Secret123!",
            "full_name": "Test User",
        },
    )
    assert st == 200 and reg["token"]

    st, login_email = await asgi_request(
        "POST",
        "/api/v1/auth/login",
        json_body={"identifier": uemail, "password": "Secret123!"},
    )
    assert st == 200 and login_email["user"]["username"] == uname
    token = login_email["token"]

    # Update profile with specific allergy & skin concerns
    st, prof = await asgi_request(
        "PUT",
        "/api/v1/profile",
        auth_token=token,
        json_body={
            "full_name": "Ayse Test",
            "age_group": "25-34",
            "skin_type": "sensitive",
            "skin_concerns": ["acne_prone", "pregnancy_nursing"],
            "allergies": ["METHYLPARABEN"],
            "avoid_groups": ["fragrance", "parabens"],
            "notes": "No fragrance please",
        },
    )
    assert st == 200 and "METHYLPARABEN" in prof["allergies"]

    # Personalized Analyze (automatically uses user profile & saves scan history)
    t0 = time.time()
    st, data = await asgi_request(
        "POST",
        "/api/v1/analyze",
        auth_token=token,
        json_body={
            "raw_text": "Aqua, Glycerin, Methylparaben, Sodium Hyaluronate, Parfum",
            "top_k_shap": 5,
            "product_name": "Test Moisturizer",
            "brands": "TestBrand",
        },
    )
    dt = time.time() - t0
    print(f"PERSONALIZED ANALYZE ({dt:.2f}s):", st, data["summary"]["personalized"])
    assert st == 200
    assert data["summary"]["total_parsed"] == 5
    assert data["summary"]["analyzed_count"] == 3
    assert data["summary"]["unmapped_count"] == 2
    pers = data["summary"]["personalized"]
    assert pers["profile_active"] is True
    assert pers["allergy_hits_count"] == 1
    assert pers["avoid_hits_count"] >= 2
    assert pers["verdict_level"] == "avoid"
    scan_id = data["summary"]["scan_id"]
    assert scan_id is not None

    # Methylparaben should carry critical allergy alert
    mp = next(x for x in data["ingredients"] if x.get("inci_name") == "METHYLPARABEN")
    assert any(a["severity"] == "critical" and a["category"] == "allergy" for a in mp["personal_alerts"])

    # Scan history + favorite toggle + reload + delete
    st, hist = await asgi_request("GET", "/api/v1/history", auth_token=token)
    assert st == 200 and any(h["id"] == scan_id for h in hist["items"])

    st, fav = await asgi_request(
        "PATCH",
        f"/api/v1/history/{scan_id}/favorite",
        auth_token=token,
        json_body={"is_favorite": True},
    )
    assert st == 200 and fav["is_favorite"] is True

    st, detail = await asgi_request(
        "GET", f"/api/v1/history/{scan_id}", auth_token=token
    )
    assert st == 200 and detail["analysis"]["summary"]["total_parsed"] == 5

    # Compare endpoint
    st, cmp_res = await asgi_request(
        "POST",
        "/api/v1/compare",
        auth_token=token,
        json_body={
            "product_a": {
                "name": "Clean Hydrator",
                "raw_text": "Aqua, Glycerin, Panthenol, Sodium Hyaluronate, Niacinamide",
            },
            "product_b": {
                "name": "Perfumed Cream",
                "raw_text": "Aqua, Glycerin, Methylparaben, Parfum",
            },
        },
    )
    print("COMPARE:", st, cmp_res["recommended_pick"], cmp_res["summary_reason_tr"])
    assert st == 200 and cmp_res["recommended_pick"] == "A"

    # Change password + clear history + delete account
    st_bad_pw, _ = await asgi_request(
        "POST",
        "/api/v1/auth/change-password",
        auth_token=token,
        json_body={"current_password": "Wrong123!", "new_password": "NewStrong1!"},
    )
    assert st_bad_pw == 400

    st_pw_ok, _ = await asgi_request(
        "POST",
        "/api/v1/auth/change-password",
        auth_token=token,
        json_body={"current_password": "Secret123!", "new_password": "NewStrong1!"},
    )
    assert st_pw_ok == 200

    st_clr, clr_res = await asgi_request(
        "DELETE", "/api/v1/history", auth_token=token
    )
    assert st_clr == 200 and clr_res["deleted_count"] >= 1

    st_del_acc, _ = await asgi_request(
        "DELETE",
        "/api/v1/auth/account",
        auth_token=token,
        json_body={"password": "NewStrong1!"},
    )
    assert st_del_acc == 200

    st_after_del, _ = await asgi_request("GET", "/api/v1/auth/me", auth_token=token)
    assert st_after_del == 401

    st, err400 = await asgi_request("POST", "/api/v1/analyze", json_body={"raw_text": " , , "})
    assert st == 400 and err400["error_code"] == "EMPTY_INGREDIENT_LIST"

    many = ", ".join(f"UNLISTED_COMPOUND_{i}" for i in range(205))
    st, err422 = await asgi_request("POST", "/api/v1/analyze", json_body={"raw_text": many})
    assert st == 422 and err422["error_code"] == "MAX_INGREDIENTS_EXCEEDED"

    # Security middleware checks: 413 Payload Too Large + Optional X-App-Key guard
    st_big, err413 = await asgi_request(
        "POST",
        "/api/v1/analyze",
        json_body={"raw_text": "Aqua"},
        extra_headers={"Content-Length": str(10 * 1024 * 1024)},
    )
    assert st_big == 413 and err413["error_code"] == "PAYLOAD_TOO_LARGE"

    os.environ["COSMETICXAI_APP_KEY"] = "test-secret-app-key"
    try:
        st_no_key, err403 = await asgi_request(
            "GET", "/api/v1/products/search", query_string="q=nivea"
        )
        assert st_no_key == 403 and err403["error_code"] == "FORBIDDEN_CLIENT"

        st_with_key, _ = await asgi_request(
            "GET",
            "/api/v1/products/search",
            query_string="q=nivea",
            extra_headers={"X-App-Key": "test-secret-app-key"},
        )
        assert st_with_key == 200
    finally:
        os.environ.pop("COSMETICXAI_APP_KEY", None)

    # Image proxy SSRF protection: reject any host other than images.openbeautyfacts.org
    st_ssrf, err_ssrf = await asgi_request(
        "GET",
        "/api/v1/products/image-proxy",
        query_string="url=https://evil.example.com/payload.jpg",
    )
    assert st_ssrf == 400 and err_ssrf["error_code"] == "INVALID_IMAGE_HOST"

    # Web / iOS Safari PWA root check (when compiled web_dist or build/web exists)
    web_dist_index = BACKEND_DIR / "web_dist" / "index.html"
    build_web_index = BACKEND_DIR.parent / "mobile_app" / "build" / "web" / "index.html"
    if web_dist_index.exists() or build_web_index.exists():
        st_web, web_body = await asgi_request("GET", "/")
        assert st_web == 200 and "CosmeticXAI" in web_body.get("_raw_text", "")
        print("WEB PWA ROOT SERVED: 200 OK")

    print("ALL API TESTS PASSED!")


if __name__ == "__main__":
    asyncio.run(main())
