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
    raw_body: Optional[bytes] = None,
    omit_content_length: bool = False,
    return_headers: bool = False,
) -> Any:
    """Invoke the FastAPI ASGI app directly in-process without TCP sockets."""
    if raw_body is not None:
        body_bytes = raw_body
    elif json_body is not None:
        body_bytes = json.dumps(json_body).encode("utf-8")
    else:
        body_bytes = b""
    headers = [(b"host", b"testserver")]
    if json_body is not None or raw_body is not None:
        headers.append((b"content-type", b"application/json"))
        if not omit_content_length:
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
    response_headers: Dict[str, str] = {}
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
            for hk, hv in message.get("headers", []):
                response_headers[hk.decode("latin1").lower()] = hv.decode("latin1")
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
    if return_headers:
        return status_code, payload, response_headers
    return status_code, payload


async def main() -> None:
    t_load = time.time()
    state.load()
    print(f"Loaded {len(state.bundles)} models in {time.time() - t_load:.2f}s")

    st, health, health_headers = await asgi_request(
        "GET", "/api/v1/health", return_headers=True
    )
    print("HEALTH:", st, health)
    assert st == 200
    assert health["status"] == "healthy"
    assert health["models_loaded"] == 12
    assert health["cosing_entries_count"] == 24074
    assert health["products_count"] >= 23000
    assert health_headers.get("x-content-type-options") == "nosniff"
    assert health_headers.get("x-frame-options") == "DENY"
    assert health_headers.get("referrer-policy") == "no-referrer"
    assert health_headers.get("x-permitted-cross-domain-policies") == "none"
    assert "camera=(self)" in health_headers.get("permissions-policy", "")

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
    old_session_token = reg["token"]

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

    # Password change must revoke other active sessions while keeping the current session
    st_old_sess, _ = await asgi_request("GET", "/api/v1/auth/me", auth_token=old_session_token)
    assert st_old_sess == 401
    st_cur_sess, _ = await asgi_request("GET", "/api/v1/auth/me", auth_token=token)
    assert st_cur_sess == 200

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

    # Chunked body-size enforcement (no Content-Length header, > 6 MB raw payload -> 413)
    st_chunk_big, err_chunk413 = await asgi_request(
        "POST",
        "/api/v1/analyze",
        raw_body=b"x" * (6 * 1024 * 1024 + 64),
        omit_content_length=True,
    )
    assert st_chunk_big == 413 and err_chunk413["error_code"] == "PAYLOAD_TOO_LARGE"

    # Shared demo account protection: cannot delete or change password
    st_demo, demo_res = await asgi_request("POST", "/api/v1/auth/demo")
    assert st_demo == 200 and demo_res["token"]
    demo_tok = demo_res["token"]
    st_demo_del, err_demo_del = await asgi_request(
        "DELETE", "/api/v1/auth/account", auth_token=demo_tok
    )
    assert st_demo_del == 403 and err_demo_del["error_code"] == "DEMO_ACCOUNT_PROTECTED"
    st_demo_pw, err_demo_pw = await asgi_request(
        "POST",
        "/api/v1/auth/change-password",
        auth_token=demo_tok,
        json_body={"current_password": "cosmeticxai_demo", "new_password": "NewStrong1!"},
    )
    assert st_demo_pw == 403 and err_demo_pw["error_code"] == "DEMO_ACCOUNT_PROTECTED"
    await asgi_request("POST", "/api/v1/auth/logout", auth_token=demo_tok)

    # Verified catalog barcode overwrite protection (catalog poisoning prevention)
    first_catalog_barcode = prod_res["results"][0]["barcode"]
    st_poison, err_poison = await asgi_request(
        "POST",
        "/api/v1/barcode/register",
        json_body={
            "barcode": first_catalog_barcode,
            "product_name": "Spoofed",
            "raw_text": "Aqua, Glycerin",
        },
    )
    assert st_poison == 409 and err_poison["error_code"] == "BARCODE_PROTECTED"

    # OCR image enhance error sanitization (rejects invalid base64 without leaking tracebacks)
    st_bad_img, err_bad_img = await asgi_request(
        "POST",
        "/api/v1/ocr/enhance",
        json_body={"image_base64": "not-valid-base64!!!"},
    )
    assert st_bad_img == 400 and err_bad_img["error_code"] == "IMAGE_ENHANCE_ERROR"
    assert "Traceback" not in err_bad_img["detail"]

    # Image proxy SSRF & parser-ambiguity protection: reject any host/port/userinfo/traversal trick
    for bad_proxy_url in (
        "https://evil.example.com/payload.jpg",
        "http://images.openbeautyfacts.org/images/products/test.jpg",
        "https://images.openbeautyfacts.org@evil.example.com/payload.jpg",
        "https://images.openbeautyfacts.org.evil.example.com/payload.jpg",
        "https://images.openbeautyfacts.org:8443/images/products/test.jpg",
        "https://images.openbeautyfacts.org/../../etc/passwd",
        "https://images.openbeautyfacts.org/%5c@evil.example.com/a.jpg".replace("%5c", "\\"),
    ):
        st_ssrf, err_ssrf = await asgi_request(
            "GET",
            "/api/v1/products/image-proxy",
            query_string=f"url={bad_proxy_url}",
        )
        assert st_ssrf == 400 and err_ssrf["error_code"] == "INVALID_IMAGE_HOST", bad_proxy_url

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
