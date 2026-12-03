"""Security middleware for public internet deployment of CosmeticXAI API.

Provides:
- Sliding-window per-IP rate limiting (strict on auth & heavy ML/OCR endpoints)
- Max request body size enforcement (prevents large-payload memory exhaustion)
- Optional shared X-App-Key guard (blocks random internet scanners/bots)
- Standard HTTP security response headers
"""

from __future__ import annotations

import hmac
import os
import time
from collections import defaultdict, deque
from typing import Deque, Dict, Tuple

from fastapi import Request
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.responses import Response


MAX_BODY_BYTES = 6 * 1024 * 1024  # 6 MB (supports cropped label base64 images)

# (max_requests, window_seconds) per endpoint tier
AUTH_LIMIT: Tuple[int, int] = (20, 300)  # 20 auth attempts / 5 min / IP
HEAVY_LIMIT: Tuple[int, int] = (35, 60)  # 35 ML/OCR calls / min / IP
GENERAL_LIMIT: Tuple[int, int] = (180, 60)  # 180 general calls / min / IP

AUTH_PREFIXES = (
    "/api/v1/auth/login",
    "/api/v1/auth/register",
    "/api/v1/auth/change-password",
)
HEAVY_PREFIXES = (
    "/api/v1/analyze",
    "/api/v1/compare",
    "/api/v1/ocr/",
)
APP_KEY_EXEMPT_PATHS = (
    "/api/v1/health",
    "/api/v1/molecule/image",
    "/api/v1/products/image-proxy",
)


def _extract_client_ip(request: Request) -> str:
    """Resolve real client IP behind Cloudflare Tunnel or standard reverse proxies."""
    cf_ip = request.headers.get("cf-connecting-ip")
    if cf_ip and cf_ip.strip():
        return cf_ip.strip()
    xff = request.headers.get("x-forwarded-for")
    if xff and xff.strip():
        return xff.split(",")[0].strip()
    if request.client and request.client.host:
        return request.client.host
    return "unknown"


class SecurityMiddleware(BaseHTTPMiddleware):
    """Combined rate limiting, payload size cap, optional app key, and security headers."""

    def __init__(self, app) -> None:
        super().__init__(app)
        self._buckets: Dict[Tuple[str, str], Deque[float]] = defaultdict(deque)

    def _check_rate_limit(self, ip: str, path: str) -> Tuple[bool, int]:
        if os.environ.get("COSMETICXAI_DISABLE_RATELIMIT") == "1":
            return True, 0

        if any(path.startswith(p) for p in AUTH_PREFIXES):
            tier = "auth"
            max_req, window = AUTH_LIMIT
        elif any(path.startswith(p) for p in HEAVY_PREFIXES):
            tier = "heavy"
            max_req, window = HEAVY_LIMIT
        else:
            tier = "general"
            max_req, window = GENERAL_LIMIT

        now = time.monotonic()
        dq = self._buckets[(ip, tier)]
        cutoff = now - window
        while dq and dq[0] < cutoff:
            dq.popleft()

        if len(dq) >= max_req:
            retry_after = max(1, int(dq[0] + window - now))
            return False, retry_after

        dq.append(now)
        return True, 0

    def _add_security_headers(self, response: Response) -> Response:
        response.headers.setdefault("X-Content-Type-Options", "nosniff")
        response.headers.setdefault("X-Frame-Options", "DENY")
        response.headers.setdefault("Referrer-Policy", "no-referrer")
        response.headers.setdefault(
            "Permissions-Policy", "camera=(self), microphone=(), geolocation=()"
        )
        return response

    async def dispatch(self, request: Request, call_next) -> Response:
        path = request.url.path

        # 1. Payload size guard via Content-Length header(s)
        for cl_header in request.headers.getlist("content-length"):
            try:
                if int(cl_header) > MAX_BODY_BYTES:
                    return self._add_security_headers(
                        JSONResponse(
                            status_code=413,
                            content={
                                "error_code": "PAYLOAD_TOO_LARGE",
                                "detail": "Request payload exceeds the 6 MB security limit.",
                            },
                        )
                    )
            except ValueError:
                pass

        # 2. Optional App Key guard (enabled automatically when COSMETICXAI_APP_KEY env var is set)
        expected_key = os.environ.get("COSMETICXAI_APP_KEY", "").strip()
        if (
            expected_key
            and request.method.upper() != "OPTIONS"
            and path.startswith("/api/v1/")
            and not any(path.startswith(ex) for ex in APP_KEY_EXEMPT_PATHS)
        ):
            provided_key = request.headers.get("x-app-key", "").strip()
            if not provided_key or not hmac.compare_digest(provided_key, expected_key):
                return self._add_security_headers(
                    JSONResponse(
                        status_code=403,
                        content={
                            "error_code": "FORBIDDEN_CLIENT",
                            "detail": "Access denied: missing or invalid application key.",
                        },
                    )
                )

        # 3. Sliding-window rate limit per IP + tier
        if path.startswith("/api/v1/"):
            client_ip = _extract_client_ip(request)
            allowed, retry_after = self._check_rate_limit(client_ip, path)
            if not allowed:
                return self._add_security_headers(
                    JSONResponse(
                        status_code=429,
                        headers={"Retry-After": str(retry_after)},
                        content={
                            "error_code": "RATE_LIMIT_EXCEEDED",
                            "detail": f"Too many requests. Please wait {retry_after} seconds and try again.",
                        },
                    )
                )

        response = await call_next(request)
        return self._add_security_headers(response)
