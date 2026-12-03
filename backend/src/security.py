"""Security middleware for public internet deployment of BeautyMe API.

Provides:
- Sliding-window per-IP rate limiting with bounded memory (strict on auth & heavy ML/OCR endpoints)
- Max request body size enforcement for BOTH Content-Length and chunked transfers
- Optional shared X-App-Key guard (blocks random internet scanners/bots)
- Standard HTTP security response headers
"""

from __future__ import annotations

import hmac
import os
import time
from collections import defaultdict, deque
from typing import Any, Callable, Deque, Dict, List, Tuple

from starlette.datastructures import Headers, MutableHeaders
from starlette.responses import JSONResponse


MAX_BODY_BYTES = 6 * 1024 * 1024  # 6 MB (supports cropped label base64 images)
MAX_RATE_LIMIT_BUCKETS = 4096

# (max_requests, window_seconds) per endpoint tier
AUTH_LIMIT: Tuple[int, int] = (20, 300)  # 20 auth attempts / 5 min / IP
HEAVY_LIMIT: Tuple[int, int] = (35, 60)  # 35 ML/OCR/write calls / min / IP
GENERAL_LIMIT: Tuple[int, int] = (180, 60)  # 180 general calls / min / IP

AUTH_PREFIXES = (
    "/api/v1/auth/login",
    "/api/v1/auth/register",
    "/api/v1/auth/demo",
    "/api/v1/auth/change-password",
)
HEAVY_PREFIXES = (
    "/api/v1/analyze",
    "/api/v1/compare",
    "/api/v1/ocr/",
    "/api/v1/barcode/register",
)
APP_KEY_EXEMPT_PATHS = (
    "/api/v1/health",
    "/api/v1/molecule/image",
    "/api/v1/products/image-proxy",
)


def _extract_client_ip(scope: Dict[str, Any], headers: Headers) -> str:
    """Resolve real client IP behind Cloudflare Tunnel or standard reverse proxies."""
    cf_ip = headers.get("cf-connecting-ip")
    if cf_ip and cf_ip.strip():
        return cf_ip.strip()[:64]
    xff = headers.get("x-forwarded-for")
    if xff and xff.strip():
        return xff.split(",")[0].strip()[:64]
    client = scope.get("client")
    if client and len(client) >= 1 and client[0]:
        return str(client[0])[:64]
    return "unknown"


class SecurityMiddleware:
    """Pure ASGI security middleware: rate limiting, true body size cap, app key, and headers."""

    def __init__(self, app: Callable) -> None:
        self.app = app
        self._buckets: Dict[Tuple[str, str], Deque[float]] = defaultdict(deque)

    def _prune_buckets(self, now: float) -> None:
        """Evict expired IP buckets to guarantee bounded RAM under IP-spoofing floods."""
        max_window = max(AUTH_LIMIT[1], HEAVY_LIMIT[1], GENERAL_LIMIT[1])
        stale_keys = [
            k
            for k, dq in self._buckets.items()
            if not dq or (now - dq[-1]) > max_window
        ]
        for k in stale_keys:
            self._buckets.pop(k, None)
        if len(self._buckets) > MAX_RATE_LIMIT_BUCKETS:
            # Drop oldest-active half to stay strictly bounded
            ordered = sorted(
                self._buckets.items(), key=lambda kv: kv[1][-1] if kv[1] else 0.0
            )
            for k, _ in ordered[: len(ordered) // 2]:
                self._buckets.pop(k, None)

    def _check_rate_limit(self, ip: str, path: str) -> Tuple[bool, int]:
        if (
            os.environ.get("BEAUTYME_DISABLE_RATELIMIT") == "1"
            or os.environ.get("COSMETICXAI_DISABLE_RATELIMIT") == "1"
        ):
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
        if len(self._buckets) > MAX_RATE_LIMIT_BUCKETS:
            self._prune_buckets(now)

        dq = self._buckets[(ip, tier)]
        cutoff = now - window
        while dq and dq[0] < cutoff:
            dq.popleft()

        if len(dq) >= max_req:
            retry_after = max(1, int(dq[0] + window - now))
            return False, retry_after

        dq.append(now)
        return True, 0

    def _apply_security_headers(
        self, raw_headers: List[Tuple[bytes, bytes]], is_https: bool
    ) -> None:
        mutable = MutableHeaders(raw=raw_headers)
        mutable.setdefault("x-content-type-options", "nosniff")
        mutable.setdefault("x-frame-options", "DENY")
        mutable.setdefault("referrer-policy", "no-referrer")
        mutable.setdefault("x-permitted-cross-domain-policies", "none")
        mutable.setdefault(
            "permissions-policy", "camera=(self), microphone=(), geolocation=()"
        )
        if (
            is_https
            or os.environ.get("BEAUTYME_PUBLIC_MODE") == "1"
            or os.environ.get("COSMETICXAI_PUBLIC_MODE") == "1"
        ):
            mutable.setdefault(
                "strict-transport-security", "max-age=31536000; includeSubDomains"
            )

    async def _send_json_error(
        self,
        scope: Dict[str, Any],
        receive: Callable,
        send: Callable,
        status_code: int,
        content: Dict[str, Any],
        is_https: bool,
        extra_headers: Dict[str, str] | None = None,
    ) -> None:
        resp = JSONResponse(
            status_code=status_code,
            content=content,
            headers=extra_headers,
        )

        async def _send_with_headers(message: Dict[str, Any]) -> None:
            if message["type"] == "http.response.start":
                hdrs = list(message.get("headers", []))
                self._apply_security_headers(hdrs, is_https)
                message = {**message, "headers": hdrs}
            await send(message)

        await resp(scope, receive, _send_with_headers)

    async def __call__(
        self, scope: Dict[str, Any], receive: Callable, send: Callable
    ) -> None:
        if scope.get("type") != "http":
            await self.app(scope, receive, send)
            return

        path = scope.get("path", "")
        method = str(scope.get("method", "GET")).upper()
        headers = Headers(scope=scope)
        is_https = (
            scope.get("scheme") == "https"
            or headers.get("x-forwarded-proto", "").lower() == "https"
        )

        # 1. Fast payload size guard via Content-Length header(s)
        for cl_header in headers.getlist("content-length"):
            try:
                if int(cl_header) > MAX_BODY_BYTES:
                    await self._send_json_error(
                        scope,
                        receive,
                        send,
                        status_code=413,
                        content={
                            "error_code": "PAYLOAD_TOO_LARGE",
                            "detail": "Request payload exceeds the 6 MB security limit.",
                        },
                        is_https=is_https,
                    )
                    return
            except ValueError:
                await self._send_json_error(
                    scope,
                    receive,
                    send,
                    status_code=400,
                    content={
                        "error_code": "INVALID_CONTENT_LENGTH",
                        "detail": "Malformed Content-Length header.",
                    },
                    is_https=is_https,
                )
                return

        # 2. Optional App Key guard (enabled automatically when BEAUTYME_APP_KEY env var is set)
        expected_key = (
            os.environ.get("BEAUTYME_APP_KEY")
            or os.environ.get("COSMETICXAI_APP_KEY")
            or ""
        ).strip()
        if (
            expected_key
            and method != "OPTIONS"
            and path.startswith("/api/v1/")
            and not any(path.startswith(ex) for ex in APP_KEY_EXEMPT_PATHS)
        ):
            provided_key = headers.get("x-app-key", "").strip()
            if not provided_key or not hmac.compare_digest(provided_key, expected_key):
                await self._send_json_error(
                    scope,
                    receive,
                    send,
                    status_code=403,
                    content={
                        "error_code": "FORBIDDEN_CLIENT",
                        "detail": "Access denied: missing or invalid application key.",
                    },
                    is_https=is_https,
                )
                return

        # 3. Sliding-window rate limit per IP + tier
        if path.startswith("/api/v1/"):
            client_ip = _extract_client_ip(scope, headers)
            allowed, retry_after = self._check_rate_limit(client_ip, path)
            if not allowed:
                await self._send_json_error(
                    scope,
                    receive,
                    send,
                    status_code=429,
                    content={
                        "error_code": "RATE_LIMIT_EXCEEDED",
                        "detail": f"Too many requests. Please wait {retry_after} seconds and try again.",
                    },
                    is_https=is_https,
                    extra_headers={"Retry-After": str(retry_after)},
                )
                return

        # 4. True streaming body-size guard for body-bearing API methods
        #    (prevents Transfer-Encoding: chunked or spoofed Content-Length bypass)
        downstream_receive = receive
        if path.startswith("/api/v1/") and method in ("POST", "PUT", "PATCH", "DELETE"):
            chunks: List[bytes] = []
            received_bytes = 0
            while True:
                message = await receive()
                msg_type = message.get("type")
                if msg_type == "http.disconnect":
                    return
                if msg_type == "http.request":
                    chunk = message.get("body", b"")
                    if chunk:
                        received_bytes += len(chunk)
                        if received_bytes > MAX_BODY_BYTES:
                            await self._send_json_error(
                                scope,
                                receive,
                                send,
                                status_code=413,
                                content={
                                    "error_code": "PAYLOAD_TOO_LARGE",
                                    "detail": "Request payload exceeds the 6 MB security limit.",
                                },
                                is_https=is_https,
                            )
                            return
                        chunks.append(chunk)
                    if not message.get("more_body", False):
                        break

            full_body = b"".join(chunks)
            body_sent = False

            async def _replay_receive() -> Dict[str, Any]:
                nonlocal body_sent
                if not body_sent:
                    body_sent = True
                    return {
                        "type": "http.request",
                        "body": full_body,
                        "more_body": False,
                    }
                return await receive()

            downstream_receive = _replay_receive

        async def _send_with_sec_headers(message: Dict[str, Any]) -> None:
            if message["type"] == "http.response.start":
                hdrs = list(message.get("headers", []))
                self._apply_security_headers(hdrs, is_https)
                message = {**message, "headers": hdrs}
            await send(message)

        await self.app(scope, downstream_receive, _send_with_sec_headers)
