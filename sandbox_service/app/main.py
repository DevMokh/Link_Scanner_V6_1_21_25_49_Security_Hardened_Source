from __future__ import annotations

import asyncio
import hmac
import ipaddress
import os
import re
import socket
import time
from threading import BoundedSemaphore
from collections import deque
from typing import Any, Awaitable, Callable
from urllib.parse import urlsplit, urlunsplit

from fastapi import FastAPI, Header, HTTPException, Request
from pydantic import BaseModel, ConfigDict, Field
from starlette.responses import JSONResponse
from playwright.async_api import Browser, Error as PlaywrightError, async_playwright

APP_VERSION = "1.2.3"
MAX_URL_LENGTH = 2048
MAX_API_BODY_BYTES = 4096
MAX_BODY_READ_SECONDS = 5.0
MAX_REQUESTS = 60
MAX_DOCUMENT_SECONDS = 12
MAX_SESSION_SECONDS = 24
MAX_SCRIPT_TEXT = 64_000
MAX_BLOCKED_RECORDS = 100
MAX_CONCURRENT_SESSIONS = 2
MAX_AUTH_FAILURES = 30
AUTH_WINDOW_SECONDS = 60.0
MAX_DNS_ANSWERS = 32
DNS_RESOLUTION_TIMEOUT_SECONDS = 3.0
ALLOWED_PORTS = {80, 443, 8080, 8443}
ALLOWED_RESOURCE_TYPES = {"document", "script", "stylesheet", "xhr", "fetch"}
CHALLENGE_RE = re.compile(
    r"captcha|verify\s+you\s+are\s+human|just\s+a\s+moment|cf-chl-|challenge-platform|"
    r"bot\s+check|automated\s+access|access\s+denied|datadome|imperva|perimeterx",
    re.I,
)

def validate_api_key(value: str) -> str:
    """Reject empty, short, and common template values before the API starts."""
    key = value.strip()
    template_prefixes = ("REPLACE_", "CHANGE_ME", "YOUR_", "SET_ME")
    if len(key) < 32 or key.upper().startswith(template_prefixes):
        raise RuntimeError(
            "LINK_SCANNER_API_KEY must be a non-placeholder random value of at least 32 characters"
        )
    return key


def is_valid_bearer_authorization(authorization: str | None, configured_key: str) -> bool:
    """Validate a bounded bearer token without Unicode compare_digest failures."""
    if not authorization or not authorization.startswith("Bearer "):
        return False
    supplied = authorization[7:].strip()
    if not supplied or len(supplied) > 256:
        return False
    return hmac.compare_digest(supplied.encode("utf-8"), configured_key.encode("utf-8"))


api_key = validate_api_key(os.environ.get("LINK_SCANNER_API_KEY", ""))

app = FastAPI(
    title="Link Scanner Isolated Chromium Sandbox",
    version=APP_VERSION,
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)
session_slots = BoundedSemaphore(MAX_CONCURRENT_SESSIONS)
# One API key is configured per deployment, so the limit is global per key.
# This avoids treating every caller as the reverse proxy's shared IP address.
rate_bucket: deque[float] = deque()
auth_failure_bucket: deque[float] = deque()


class AnalyzeRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    url: str = Field(min_length=8, max_length=MAX_URL_LENGTH)


class RequestBodyLimitMiddleware:
    """Bound API body memory use, including requests without Content-Length."""

    def __init__(self, app: Any, max_bytes: int = MAX_API_BODY_BYTES) -> None:
        self.app = app
        self.max_bytes = max_bytes

    async def __call__(self, scope: dict[str, Any], receive: Any, send: Any) -> None:
        if (
            scope.get("type") != "http"
            or scope.get("method") != "POST"
            or scope.get("path") != "/v1/analyze"
        ):
            await self.app(scope, receive, send)
            return

        headers = {key.lower(): value for key, value in scope.get("headers", [])}
        content_length = headers.get(b"content-length")
        if content_length is not None:
            try:
                declared_length = int(content_length)
            except ValueError:
                response = JSONResponse({"detail": "Invalid Content-Length"}, status_code=400)
                await response(scope, receive, send)
                return
            if declared_length < 0 or declared_length > self.max_bytes:
                response = JSONResponse({"detail": "Request body too large"}, status_code=413)
                await response(scope, receive, send)
                return

        chunks = bytearray()
        # A size limit alone does not stop a client from sending a tiny body
        # extremely slowly. Apply one total deadline to the entire body read.
        body_deadline = time.monotonic() + MAX_BODY_READ_SECONDS
        while True:
            remaining = body_deadline - time.monotonic()
            if remaining <= 0:
                response = JSONResponse({"detail": "Request body read timed out"}, status_code=408)
                await response(scope, receive, send)
                return
            try:
                message = await asyncio.wait_for(receive(), timeout=remaining)
            except asyncio.TimeoutError:
                response = JSONResponse({"detail": "Request body read timed out"}, status_code=408)
                await response(scope, receive, send)
                return
            if message["type"] == "http.disconnect":
                return
            chunk = message.get("body", b"")
            if len(chunks) + len(chunk) > self.max_bytes:
                response = JSONResponse({"detail": "Request body too large"}, status_code=413)
                await response(scope, receive, send)
                return
            chunks.extend(chunk)
            if not message.get("more_body", False):
                break

        replayed = False

        async def replay_receive() -> dict[str, Any]:
            nonlocal replayed
            if not replayed:
                replayed = True
                return {"type": "http.request", "body": bytes(chunks), "more_body": False}
            return {"type": "http.disconnect"}

        await self.app(scope, replay_receive, send)


app.add_middleware(RequestBodyLimitMiddleware)


def parse_public_http_url(raw: str) -> tuple[str, str, int]:
    """Validate and canonicalize an HTTP URL before any network access."""
    if not isinstance(raw, str):
        raise ValueError("URL must be text")
    if len(raw) > MAX_URL_LENGTH:
        raise ValueError("URL exceeds the configured length limit")
    # urllib.parse strips embedded CR/LF/TAB characters. Reject controls before
    # parsing so the validator and the browser cannot disagree on the URL.
    if any(ord(char) < 0x20 or ord(char) == 0x7F for char in raw):
        raise ValueError("URL contains forbidden control characters")

    value = raw.strip()
    if not value:
        raise ValueError("URL is empty")
    try:
        parsed = urlsplit(value)
    except ValueError as exc:
        raise ValueError("URL authority is malformed") from exc

    scheme = parsed.scheme.lower()
    if scheme not in {"http", "https"}:
        raise ValueError("Only HTTP and HTTPS URLs are allowed")
    if not parsed.netloc or not parsed.hostname:
        raise ValueError("URL must contain a public hostname and no embedded credentials")
    if "@" in parsed.netloc or parsed.username is not None or parsed.password is not None:
        raise ValueError("Embedded URL credentials are not allowed")

    # Backslashes and percent escapes in an authority are parsed differently by
    # RFC-oriented and browser-oriented URL parsers. Reject them before DNS.
    if "\\" in parsed.netloc or "%" in parsed.netloc:
        raise ValueError("URL authority contains a forbidden backslash or percent escape")

    raw_host = parsed.hostname
    if any(separator in raw_host for separator in ("\u3002", "\uff0e", "\uff61")):
        raise ValueError("Unicode dot separators are not allowed in hostnames")

    try:
        explicit_port = parsed.port
    except ValueError as exc:
        raise ValueError("URL contains an invalid port") from exc
    if explicit_port is not None and explicit_port not in ALLOWED_PORTS:
        raise ValueError("Target port is not allowed by this scanner")

    # Canonicalize IP literals and IDNs before local-name checks and DNS. This
    # keeps the resolver and Chromium on the same ASCII hostname.
    try:
        literal = ipaddress.ip_address(raw_host)
    except ValueError:
        literal = None

    if literal is not None:
        host = literal.compressed.lower()
    else:
        if ":" in raw_host:
            raise ValueError("IPv6 host must be a valid bracketed address")
        try:
            host = raw_host.encode("idna").decode("ascii").lower()
        except UnicodeError as exc:
            raise ValueError("Target hostname cannot be normalized safely") from exc

        # Permit one DNS root dot, but not repeated trailing separators.
        if host.endswith(".."):
            raise ValueError("Target hostname contains repeated trailing dots")
        if host.endswith("."):
            host = host[:-1]
        if not host or len(host) > 253:
            raise ValueError("Target hostname is empty or too long")

        labels = host.split(".")
        label_pattern = re.compile(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?")
        if any(not label_pattern.fullmatch(label) for label in labels):
            raise ValueError("Target hostname contains an invalid DNS label")
        if len(labels) < 2 and host != "localhost":
            raise ValueError("Single-label/local hostnames are not allowed")

        # Prevent libc/DNS shorthand interpretations such as 127.1, 2130706433,
        # octal-looking IPv4, or hexadecimal integer hosts.
        numeric_host = re.fullmatch(
            r"(?i)(?:0x[0-9a-f]+|[0-9]+)(?:\.(?:0x[0-9a-f]+|[0-9]+))*",
            host,
        )
        if numeric_host:
            try:
                host = ipaddress.ip_address(host).compressed.lower()
            except ValueError as exc:
                raise ValueError("Ambiguous numeric hostnames are not allowed") from exc

    local_suffixes = (
        ".localhost", ".local", ".internal", ".lan", ".home", ".home.arpa",
        ".corp", ".intranet", ".private", ".localdomain",
    )
    if host == "localhost" or host.endswith(local_suffixes):
        raise ValueError("Local hostnames are not allowed")

    port = explicit_port or (443 if scheme == "https" else 80)
    # Send Chromium the canonical host that was preflight-validated, rather than
    # the original potentially ambiguous Unicode authority.
    authority_host = f"[{host}]" if ":" in host else host
    authority = authority_host + (f":{explicit_port}" if explicit_port is not None else "")
    canonical_url = urlunsplit((scheme, authority, parsed.path, parsed.query, parsed.fragment))
    return canonical_url, host, port
def normalized_origin(raw_url: str) -> tuple[str, str, int]:
    """Return a canonical HTTP origin for strict same-origin browser egress."""
    _, host, port = parse_public_http_url(raw_url)
    scheme = urlsplit(raw_url.strip()).scheme.lower()
    try:
        canonical_host = host.encode("idna").decode("ascii").lower()
    except UnicodeError as exc:
        raise ValueError("Target hostname cannot be normalized safely") from exc
    return scheme, canonical_host, port


def is_same_origin(raw_url: str, expected_origin: tuple[str, str, int]) -> bool:
    """Fail closed when a browser request changes scheme, host, or port."""
    try:
        return normalized_origin(raw_url) == expected_origin
    except (TypeError, ValueError, UnicodeError):
        return False


def _prune_time_bucket(bucket: deque[float], now: float, window: float) -> None:
    while bucket and now - bucket[0] > window:
        bucket.popleft()


def _ip_is_public(value: str) -> bool:
    """Return true only for globally routable addresses safe for outbound scanning.

    Python's is_global property intentionally follows IANA reachability metadata,
    but translation/transition prefixes need an explicit deny: NAT64 can encode a
    private IPv4 destination inside an IPv6 address that otherwise looks global.
    IPv4-mapped IPv6 addresses are checked against the embedded IPv4 address.
    """
    try:
        ip = ipaddress.ip_address(value.split("%", 1)[0])
    except ValueError:
        return False

    if isinstance(ip, ipaddress.IPv6Address):
        if ip.ipv4_mapped is not None:
            return _ip_is_public(str(ip.ipv4_mapped))
        blocked_v6 = (
            ipaddress.ip_network("64:ff9b::/96"),
            ipaddress.ip_network("64:ff9b:1::/48"),
            ipaddress.ip_network("2001::/23"),
            ipaddress.ip_network("2001:db8::/32"),
            ipaddress.ip_network("2002::/16"),
            ipaddress.ip_network("3fff::/20"),
        )
        if any(ip in network for network in blocked_v6):
            return False
    else:
        # Keep application and host-firewall policy aligned. In particular,
        # ipaddress treats a couple of 192.0.0.0/24 anycast exceptions as global,
        # while the deployment firewall deliberately blocks the whole special block.
        blocked_v4 = (
            ipaddress.ip_network("192.0.0.0/24"),
            ipaddress.ip_network("192.0.2.0/24"),
            ipaddress.ip_network("192.88.99.0/24"),
            ipaddress.ip_network("198.18.0.0/15"),
            ipaddress.ip_network("198.51.100.0/24"),
            ipaddress.ip_network("203.0.113.0/24"),
        )
        if any(ip in network for network in blocked_v4):
            return False

    return bool(
        ip.is_global
        and not ip.is_reserved
        and not ip.is_multicast
        and not ip.is_unspecified
    )


async def _system_dns_resolver(host: str) -> list[str]:
    loop = asyncio.get_running_loop()
    records = await loop.getaddrinfo(host, None, type=socket.SOCK_STREAM)
    return [record[4][0] for record in records]


async def resolve_public_host(
    host: str,
    *,
    resolver: Callable[[str], Awaitable[list[str]]] | None = None,
) -> list[str]:
    """Reject empty, oversized, mixed, or non-public DNS answers.

    The resolver injection is used by tests to simulate changing and mixed DNS
    responses. This is a preflight defense only: Chromium's actual connection
    still needs the mandatory host-level egress firewall described in README.
    """
    try:
        literal = ipaddress.ip_address(host.split("%", 1)[0])
    except ValueError:
        literal = None
    if literal is not None:
        if not _ip_is_public(str(literal)):
            raise ValueError("Target resolves to a non-public IP address")
        return [str(literal)]

    resolve = resolver or _system_dns_resolver
    try:
        raw_ips = await asyncio.wait_for(
            resolve(host), timeout=DNS_RESOLUTION_TIMEOUT_SECONDS
        )
    except asyncio.TimeoutError as exc:
        raise ValueError("Hostname DNS resolution timed out") from exc

    if not raw_ips:
        raise ValueError("Hostname has no public IP address")
    if len(raw_ips) > MAX_DNS_ANSWERS:
        raise ValueError("Hostname returned too many DNS addresses")

    try:
        ips = sorted({str(ipaddress.ip_address(value.split("%", 1)[0])) for value in raw_ips})
    except (AttributeError, ValueError) as exc:
        raise ValueError("Hostname returned an invalid DNS address") from exc
    if not ips or any(not _ip_is_public(ip) for ip in ips):
        raise ValueError("Hostname has no public IP or includes a private/reserved address")
    return ips


def assess_snapshot(snapshot: Any, requested_url: str) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Analyze untrusted page-evaluation data without allowing malformed values to crash the scan."""
    malformed = False
    if not isinstance(snapshot, dict):
        snapshot = {}
        malformed = True

    required_keys = (
        "final_url", "title", "body_text", "forms", "iframes",
        "script_text", "script_text_truncated", "meta_refresh",
    )
    if any(key not in snapshot for key in required_keys):
        malformed = True

    def text_field(key: str, default: str, limit: int) -> str:
        nonlocal malformed
        value = snapshot.get(key, default)
        if not isinstance(value, str):
            malformed = True
            return default
        return value[:limit]

    final_url = text_field("final_url", requested_url, MAX_URL_LENGTH)
    title = text_field("title", "", 180)
    body = text_field("body_text", "", 12_000)
    scripts = text_field("script_text", "", MAX_SCRIPT_TEXT)
    script_truncated_value = snapshot.get("script_text_truncated", False)
    if not isinstance(script_truncated_value, bool):
        malformed = True
        script_truncated = False
    else:
        script_truncated = script_truncated_value

    def safe_parts(value: Any) -> Any | None:
        if not isinstance(value, str) or len(value) > MAX_URL_LENGTH:
            return None
        try:
            return urlsplit(value)
        except (TypeError, ValueError):
            return None

    requested = safe_parts(requested_url)
    final = safe_parts(final_url)
    if requested is None or final is None:
        malformed = True

    def origin(parts: Any | None) -> tuple[str, str, int | None] | None:
        if parts is None:
            return None
        try:
            scheme = parts.scheme.lower()
            hostname = (parts.hostname or "").rstrip(".").lower()
            port = parts.port
        except (AttributeError, TypeError, ValueError):
            return None
        if port is None:
            port = 443 if scheme == "https" else 80 if scheme == "http" else None
        return (scheme, hostname, port)

    final_origin = origin(final)
    findings: list[dict[str, Any]] = []

    def add(code: str, severity: str, title_text: str, detail: str, points: int) -> None:
        findings.append({
            "code": code,
            "severity": severity,
            "title": title_text,
            "detail": detail,
            "points": points,
        })

    raw_forms = snapshot.get("forms", [])
    if not isinstance(raw_forms, list):
        malformed = True
        raw_forms = []
    elif len(raw_forms) > 20:
        malformed = True

    password_fields = 0
    external_password_forms = 0
    for form in raw_forms[:20]:
        if not isinstance(form, dict):
            malformed = True
            continue
        if not {"action", "method", "password_fields"}.issubset(form):
            malformed = True

        raw_count = form.get("password_fields", 0)
        if isinstance(raw_count, int) and not isinstance(raw_count, bool):
            count = max(0, min(raw_count, 20))
            if raw_count < 0 or raw_count > 20:
                malformed = True
        else:
            malformed = True
            count = 0
        password_fields += count

        raw_action = form.get("action")
        action = safe_parts(raw_action)
        if action is None:
            malformed = True
        action_origin = origin(action)
        method_value = form.get("method", "get")
        if not isinstance(method_value, str):
            malformed = True
            method = "get"
        else:
            method = method_value[:32].lower()
            if len(method_value) > 32:
                malformed = True

        if count and action_origin != final_origin:
            external_password_forms += 1
            add(
                "dynamic_external_credential_form", "danger",
                "نموذج بيانات اعتماد يرسل إلى أصل مختلف",
                "رصد Chromium حقول كلمة مرور في نموذج يرسل إلى بروتوكول أو مضيف أو منفذ مختلف عن الصفحة. لم يتم إرسال النموذج.",
                28,
            )
        if count and final is not None and final.scheme.lower() == "https" and action is not None and action.scheme.lower() == "http":
            add(
                "dynamic_insecure_credential_form", "danger",
                "نموذج يرسل كلمة المرور عبر اتصال غير مشفّر",
                "الصفحة تستخدم HTTPS لكن نموذج كلمة المرور يشير إلى HTTP. لم يتم إرسال النموذج.",
                30,
            )
        if count and method not in {"get", "post"}:
            add(
                "dynamic_unusual_form_method", "warn",
                "نموذج تسجيل دخول بطريقة إرسال غير معتادة",
                "تم رصد طريقة إرسال غير معتادة في نموذج يحتوي على حقل كلمة مرور. لم يتم إرسال النموذج.",
                8,
            )

    raw_iframes = snapshot.get("iframes", [])
    if not isinstance(raw_iframes, list):
        malformed = True
        raw_iframes = []
    elif len(raw_iframes) > 30:
        malformed = True

    hidden_iframes = 0
    for frame in raw_iframes[:30]:
        if not isinstance(frame, dict):
            malformed = True
            continue
        if not {"hidden", "external"}.issubset(frame):
            malformed = True
        hidden = frame.get("hidden", False)
        external = frame.get("external", False)
        if not isinstance(hidden, bool) or not isinstance(external, bool):
            malformed = True
            continue
        if hidden and external:
            hidden_iframes += 1
    if hidden_iframes:
        add(
            "dynamic_hidden_external_iframe", "warn",
            "إطار خارجي مخفي أثناء العرض",
            f"رصد Chromium عدد {hidden_iframes} من الإطارات الخارجية المخفية. قد تكون لها استخدامات مشروعة؛ يلزم مراجعة الوجهة.",
            10,
        )

    js = scripts
    if re.search(r"\b(eval|Function)\s*\(", js) and re.search(r"\b(atob|fromCharCode|TextDecoder)\b", js):
        add(
            "dynamic_obfuscated_runtime_js", "warn",
            "JavaScript يجمع بين فك الترميز والتنفيذ الديناميكي",
            "ظهر نمط يجمع بين فك ترميز بيانات وتنفيذ JavaScript وقت التشغيل. هذا مؤشر يستحق المراجعة وليس إثباتاً منفرداً للضرر.",
            9,
        )

    challenge = bool(CHALLENGE_RE.search(f"{title} {body}"))
    if challenge:
        add(
            "dynamic_anti_automation_challenge", "info",
            "ظهرت صفحة تحدٍّ أو مكافحة أتمتة",
            "قد تمنع CAPTCHA أو حماية WAF عرض المحتوى الكامل للمحلل. عدم ظهور صفحة التصيّد لا يعني أن الرابط آمن.",
            2,
        )

    if (
        requested is not None and final is not None
        and requested.hostname and final.hostname
        and requested.hostname.lower() != final.hostname.lower()
    ):
        add(
            "dynamic_cross_host_navigation", "info",
            "تغيّر المضيف أثناء العرض الديناميكي",
            f"انتقل المتصفح من {requested.hostname} إلى {final.hostname}. راجع سلسلة التحويلات والسياق قبل الحكم.",
            3,
        )

    meta = snapshot.get("meta_refresh")
    if meta is not None and not isinstance(meta, str):
        malformed = True
    elif isinstance(meta, str) and meta.strip():
        add(
            "dynamic_meta_refresh", "info",
            "تنقل تلقائي بواسطة Meta Refresh",
            "رصد Chromium توجيهاً تلقائياً من نوع meta refresh.",
            2,
        )

    snapshot_error_value = snapshot.get("snapshot_error")
    if snapshot_error_value is not None and not isinstance(snapshot_error_value, str):
        malformed = True

    if malformed:
        add(
            "dynamic_snapshot_schema_anomaly", "warn",
            "تعذر الوثوق ببعض بيانات تحليل الصفحة",
            "أعاد المتصفح بيانات غير متوقعة أو غير مكتملة. النتيجة جزئية، وغياب مؤشرات الخطر هنا لا يُعد دليلاً على أمان الصفحة.",
            0,
        )

    signals = {
        "password_fields": min(password_fields, 100),
        "external_password_forms": min(external_password_forms, 20),
        "hidden_iframes": min(hidden_iframes, 100),
        "challenge_detected": challenge,
        "script_text_truncated": script_truncated,
        "snapshot_malformed": malformed,
    }
    return findings[:30], signals


def request_policy(method: str, resource_type: str) -> tuple[bool, str]:
    if method.upper() not in {"GET", "HEAD"}:
        return False, "non_read_method"
    if resource_type not in ALLOWED_RESOURCE_TYPES:
        return False, "resource_type"
    return True, ""


def is_main_frame_navigation(request: Any, main_frame: Any) -> bool:
    """Exclude iframe documents from the user-visible main-frame redirect chain."""
    try:
        return request.is_navigation_request() and request.frame == main_frame
    except PlaywrightError:
        return False


def _record_block(state: dict[str, Any], reason: str, resource_type: str) -> None:
    """Keep diagnostics bounded even when a page creates many blocked requests."""
    blocked = state["blocked"]
    if len(blocked) < MAX_BLOCKED_RECORDS:
        blocked.append({"reason": reason[:160], "resource_type": resource_type[:32]})


async def _guarded_request(route: Any, state: dict[str, Any]) -> None:
    request = route.request
    state["request_count"] += 1
    if state["request_count"] > MAX_REQUESTS:
        _record_block(state, "request_limit", request.resource_type)
        await route.abort("blockedbyclient")
        return
    allowed, reason = request_policy(request.method, request.resource_type)
    if not allowed:
        _record_block(state, reason, request.resource_type)
        await route.abort("blockedbyclient")
        return
    try:
        _, host, _ = parse_public_http_url(request.url)
        expected_origin = state.get("origin")
        if not isinstance(expected_origin, tuple) or not is_same_origin(request.url, expected_origin):
            state["cross_origin_blocked_count"] = state.get("cross_origin_blocked_count", 0) + 1
            _record_block(state, "cross_origin_request", request.resource_type)
            await route.abort("blockedbyclient")
            return
        # DNS validation is only defense in depth. The host firewall remains
        # mandatory because Chromium performs its own DNS lookup at connect time.
        await resolve_public_host(host)
    except Exception as exc:
        _record_block(state, str(exc), request.resource_type)
        await route.abort("blockedbyclient")
        return

    if request.resource_type == "document" and is_main_frame_navigation(
        request, state.get("main_frame")
    ):
        state["navigation_urls"].append(request.url[:MAX_URL_LENGTH])
        if len(state["navigation_urls"]) > 12:
            _record_block(state, "navigation_limit", "document")
            await route.abort("blockedbyclient")
            return
    await route.continue_()


async def _run_chromium(url: str) -> dict[str, Any]:
    started = time.monotonic()
    state: dict[str, Any] = {
        "request_count": 0,
        "blocked": [],
        "navigation_urls": [],
        "statuses": [],
        "main_frame": None,
        "websocket_count": 0,
        "origin": normalized_origin(url),
        "cross_origin_blocked_count": 0,
    }
    async with async_playwright() as playwright:
        browser: Browser = await playwright.chromium.launch(
            headless=True,
            chromium_sandbox=True,
            args=[
                "--disable-background-networking", "--disable-component-update",
                "--disable-sync", "--no-first-run", "--no-default-browser-check",
                "--disable-extensions", "--disable-cache", "--disk-cache-size=1",
                "--disable-webrtc", "--disable-features=MediaRouter,OptimizationHints,WebRtcHideLocalIpsWithMdns",
            ],
        )
        try:
            context = await browser.new_context(
                java_script_enabled=True,
                accept_downloads=False,
                service_workers="block",
                ignore_https_errors=False,
                viewport={"width": 1280, "height": 800},
                device_scale_factor=1,
                locale="en-US",
                timezone_id="UTC",
            )
            # Block form submission even when page JavaScript calls form.submit()
            # directly. Network routing separately rejects all non-GET/HEAD methods.
            await context.add_init_script("""(() => {
              document.addEventListener('submit', event => event.preventDefault(), true);
              try { Object.defineProperty(HTMLFormElement.prototype, 'submit', { value: function () {}, writable: false }); } catch (_) {}
              try { Object.defineProperty(HTMLFormElement.prototype, 'requestSubmit', { value: function () {}, writable: false }); } catch (_) {}
            })();""")
            page = await context.new_page()
            state["main_frame"] = page.main_frame
            await context.route("**/*", lambda route: _guarded_request(route, state))
            async def block_websocket(route: Any) -> None:
                state["websocket_count"] += 1
                _record_block(state, "websocket_disabled", "websocket")
                await route.close(code=1008, reason="WebSockets are disabled in the analysis sandbox")
            await context.route_web_socket("**/*", block_websocket)
            page.on("popup", lambda popup: asyncio.create_task(popup.close()))
            try:
                response = await page.goto(url, wait_until="domcontentloaded", timeout=MAX_DOCUMENT_SECONDS * 1000)
                if response is not None:
                    state["statuses"].append(response.status)
            except PlaywrightError as exc:
                state["navigation_error"] = str(exc)[:240]

            # Short observation window catches immediate JS redirects and DOM-created forms.
            try:
                await page.wait_for_timeout(1800)
            except PlaywrightError:
                pass

            snapshot: dict[str, Any] = {"final_url": page.url, "title": "", "body_text": "", "forms": [], "iframes": [], "script_text": "", "script_text_truncated": False, "meta_refresh": None}
            try:
                snapshot = await page.evaluate("""() => {
                  const origin = location.origin;
                  const forms = Array.from(document.forms).slice(0, 20).map(f => ({
                    action: f.action || location.href,
                    method: (f.method || 'get').toLowerCase(),
                    password_fields: f.querySelectorAll('input[type=password]').length
                  }));
                  const iframes = Array.from(document.querySelectorAll('iframe')).slice(0, 30).map(f => {
                    const r = f.getBoundingClientRect();
                    const style = getComputedStyle(f);
                    const hidden = style.display === 'none' || style.visibility === 'hidden' || r.width < 2 || r.height < 2;
                    let external = false;
                    try { external = new URL(f.src || location.href, location.href).origin !== origin; } catch (_) {}
                    return { hidden, external };
                  });
                  const scripts = Array.from(document.scripts).slice(0, 60).map(s => s.textContent || '').join('\\n').slice(0, 64000);
                  const body = document.body ? (document.body.innerText || '').slice(0, 12000) : '';
                  const refresh = document.querySelector('meta[http-equiv="refresh" i]');
                  return { final_url: location.href, title: document.title || '', body_text: body,
                    forms, iframes, script_text: scripts, script_text_truncated: scripts.length >= 64000,
                    meta_refresh: refresh ? refresh.content : null };
                }""")
            except PlaywrightError as exc:
                snapshot["snapshot_error"] = str(exc)[:160]
            if not isinstance(snapshot, dict):
                snapshot = {"snapshot_error": "Browser returned a non-object snapshot."}
            findings, signals = assess_snapshot(snapshot, url)
            cross_origin_blocked = state.get("cross_origin_blocked_count", 0)
            if cross_origin_blocked:
                findings.append({
                    "code": "dynamic_cross_origin_resources_blocked",
                    "severity": "info",
                    "title": "تم حظر موارد واتصالات خارج نطاق الموقع الأصلي",
                    "detail": "حظر العزل تحميل الموارد والإطارات والطلبات من أصول مختلفة لمنع تسريب عنوان الفحص أو بياناته إلى أطراف ثالثة. قد يكون العرض الديناميكي جزئيًا.",
                    "points": 0,
                })
                signals["cross_origin_requests_blocked"] = min(200, cross_origin_blocked)
            chain = []
            for candidate in state["navigation_urls"] + [snapshot.get("final_url", page.url)]:
                if isinstance(candidate, str) and candidate and (not chain or chain[-1] != candidate):
                    chain.append(candidate[:MAX_URL_LENGTH])
            return {
                "schema_version": "1",
                "analysis_status": "partial" if state.get("navigation_error") or snapshot.get("snapshot_error") or signals.get("snapshot_malformed") or cross_origin_blocked else "completed",
                "sandbox_version": APP_VERSION,
                "requested_url": url,
                "final_url": str(snapshot.get("final_url", page.url))[:MAX_URL_LENGTH],
                "page_title": str(snapshot.get("title", ""))[:180],
                "http_status": state["statuses"][-1] if state["statuses"] else None,
                "duration_ms": min(120000, int((time.monotonic() - started) * 1000)),
                "request_count": min(200, state["request_count"]),
                "blocked_request_count": min(200, len(state["blocked"])),
                "cross_origin_blocked_count": min(200, cross_origin_blocked),
                "redirect_chain": chain[:12],
                "signals": signals,
                "findings": findings,
                "limitations": [
                    "A new ephemeral browser context was used; no cookies or login state were imported.",
                    "Only GET/HEAD requests to the original page origin and selected resource types were allowed; cross-origin assets, frames, redirects, form submissions, and downloads were blocked.",
                    "Cross-origin blocking can make pages that depend on external CDNs or APIs render partially; this is an intentional privacy boundary, not a safety verdict.",
                    "The page ran JavaScript inside the container sandbox. This is not a guarantee against every browser exploit or cloaking technique.",
                    "Private/reserved IP ranges are checked before each request and should also be blocked by the host firewall.",
                ],
                "error": state.get("navigation_error") or (snapshot.get("snapshot_error") if isinstance(snapshot.get("snapshot_error"), str) else None) or ("Browser snapshot schema validation failed." if signals.get("snapshot_malformed") else None),
            }
        finally:
            await browser.close()


@app.get("/health")
async def health() -> dict[str, str]:
    return {"status": "ok", "service": "link-scanner-chromium-sandbox", "version": APP_VERSION}


@app.post("/v1/analyze")
async def analyze(payload: AnalyzeRequest, request: Request, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    if not is_valid_bearer_authorization(authorization, api_key):
        now = time.monotonic()
        _prune_time_bucket(auth_failure_bucket, now, AUTH_WINDOW_SECONDS)
        if len(auth_failure_bucket) >= MAX_AUTH_FAILURES:
            raise HTTPException(status_code=429, detail="Authentication rate limit exceeded")
        auth_failure_bucket.append(now)
        raise HTTPException(status_code=401, detail="Unauthorized")

    now = time.monotonic()
    _prune_time_bucket(rate_bucket, now, 60.0)
    if len(rate_bucket) >= 12:
        raise HTTPException(status_code=429, detail="Rate limit exceeded")
    rate_bucket.append(now)

    try:
        url, host, _ = parse_public_http_url(payload.url)
        await resolve_public_host(host)
    except Exception as exc:
        raise HTTPException(status_code=400, detail=f"Target rejected: {str(exc)[:180]}") from exc

    # Reserve a slot atomically instead of checking Semaphore.locked() and then
    # awaiting it; the old check could queue an unbounded number of requests.
    if not session_slots.acquire(blocking=False):
        raise HTTPException(status_code=429, detail="Sandbox is busy; retry later")
    try:
        return await asyncio.wait_for(_run_chromium(url), timeout=MAX_SESSION_SECONDS)
    except asyncio.TimeoutError as exc:
        raise HTTPException(status_code=504, detail="Dynamic browser analysis timed out") from exc
    except Exception as exc:
        # Do not disclose stack traces, container paths, or browser internals.
        raise HTTPException(status_code=502, detail="Isolated browser analysis failed") from exc
    finally:
        session_slots.release()
