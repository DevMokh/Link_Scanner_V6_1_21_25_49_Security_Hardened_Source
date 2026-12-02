import os
import sys
from pathlib import Path

# The module validates the API key at import time.
os.environ.setdefault("LINK_SCANNER_API_KEY", "test-key-that-is-long-enough-for-unit-testing-123456")
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.main import (
    assess_snapshot, parse_public_http_url, _ip_is_public, request_policy,
    validate_api_key, is_main_frame_navigation, _record_block, session_slots,
    MAX_BLOCKED_RECORDS, app, MAX_API_BODY_BYTES, rate_bucket,
    RequestBodyLimitMiddleware, resolve_public_host, normalized_origin, is_same_origin,
    auth_failure_bucket, MAX_AUTH_FAILURES, _guarded_request, is_valid_bearer_authorization,
)


def test_rejects_non_http_and_userinfo():
    for url in ("file:///etc/passwd", "javascript:alert(1)", "https://user:pass@example.org/"):
        try:
            parse_public_http_url(url)
            assert False, f"expected reject: {url}"
        except ValueError:
            pass


def test_rejects_localhost_exact_and_trailing_dot_variants():
    for url in (
        "http://localhost/",
        "https://localhost./",
        "http://sub.localhost./",
        "https://printer.local./",
        "http://router.lan./",
        "https://service.internal./",
    ):
        try:
            parse_public_http_url(url)
            assert False, f"expected local hostname rejection: {url}"
        except ValueError:
            pass


def test_normalizes_root_dot_for_public_hostname():
    canonical, host, port = parse_public_http_url("https://example.org./")
    assert host == "example.org"
    assert canonical == "https://example.org/"
    assert port == 443


def test_rejects_ambiguous_url_authorities_before_dns():
    for url in (
        r"https://example.com\evil.com/path",
        "https://example.com%2eevil.com/",
        "https://%65xample.com/",
        "https://localhost。",
        "https://example。com/",
        "https://example．com/",
        "https://example｡com/",
        "https://127.1/",
        "https://2130706433/",
        "https://printer/",
        "https://example.com../",
    ):
        try:
            parse_public_http_url(url)
            assert False, f"expected ambiguous authority rejection: {url!r}"
        except ValueError:
            pass


def test_canonicalizes_unicode_idn_before_browser_navigation():
    canonical, host, port = parse_public_http_url("https://bücher.example/path")
    assert host.startswith("xn--")
    assert "bücher" not in canonical
    assert canonical.startswith("https://xn--")
    assert port == 443


def test_rejects_unusual_ports():
    try:
        parse_public_http_url("https://example.org:4444/")
        assert False
    except ValueError:
        pass


def test_private_and_reserved_ips_are_not_public():
    for value in ("127.0.0.1", "10.1.2.3", "192.168.1.1", "169.254.169.254", "::1", "fc00::1"):
        assert _ip_is_public(value) is False
    assert _ip_is_public("1.1.1.1") is True


def test_ipv6_special_purpose_and_documentation_ranges_are_not_public():
    # 2001:20::/28 is benchmark-only inside 2001::/23; 3fff::/20 is documentation.
    # 4000::/2 and 8000::/1 lie outside the IPv6 global-unicast allocation.
    for value in (
        "2001:20::1", "2001:100::1", "2001:db8::1", "3fff::1",
        "4000::1", "6000::1", "8000::1", "ffff::1",
    ):
        assert _ip_is_public(value) is False, value
    assert _ip_is_public("2001:4860:4860::8888") is True


def test_ipv6_egress_firewall_blocks_non_global_unicast_ranges():
    from pathlib import Path

    script = Path(__file__).resolve().parents[1] / "deploy" / "block-private-egress.sh"
    source = script.read_text(encoding="utf-8")
    for cidr in ("::/3", "4000::/2", "8000::/1", "2001::/23", "2001:db8::/32", "3fff::/20"):
        assert cidr in source, f"missing IPv6 egress deny rule: {cidr}"


def test_dynamic_detector_finds_external_password_form_without_submitting_it():
    findings, signals = assess_snapshot({
        "final_url": "https://landing.example/",
        "forms": [{"action": "https://collector.example/collect", "method": "post", "password_fields": 1}],
        "iframes": [], "script_text": "", "body_text": "Sign in", "title": "Sign in",
        "script_text_truncated": False, "meta_refresh": None
    }, "https://landing.example/")
    assert signals["password_fields"] == 1
    assert any(x["code"] == "dynamic_external_credential_form" for x in findings)


def test_dynamic_detector_reports_hidden_external_iframe_and_captcha():
    findings, signals = assess_snapshot({
        "final_url": "https://example.org/", "forms": [],
        "iframes": [{"hidden": True, "external": True}], "script_text": "",
        "body_text": "Please verify you are human", "title": "Security check",
        "script_text_truncated": False, "meta_refresh": None
    }, "https://example.org/")
    codes = {x["code"] for x in findings}
    assert "dynamic_hidden_external_iframe" in codes
    assert "dynamic_anti_automation_challenge" in codes
    assert signals["challenge_detected"] is True



def test_dynamic_detector_marks_malformed_snapshot_as_partial_without_crashing():
    from app.main import assess_snapshot

    valid = {
        "final_url": "https://example.org/",
        "title": "Example",
        "body_text": "Sign in",
        "forms": [],
        "iframes": [],
        "script_text": "",
        "script_text_truncated": False,
        "meta_refresh": None,
    }
    malformed_samples = [
        None,
        [],
        "not-an-object",
        {**valid, "forms": "not-a-list"},
        {**valid, "forms": [None]},
        {**valid, "forms": ["bad-entry"]},
        {**valid, "forms": [{"action": "https://example.org/", "password_fields": 0}]},
        {**valid, "forms": [{"action": ["not", "a", "url"], "method": {}, "password_fields": "NaN"}]},
        {**valid, "iframes": "not-a-list"},
        {**valid, "iframes": [None]},
        {**valid, "iframes": [{}]},
        {**valid, "iframes": [{"hidden": "yes", "external": []}]},
        {**valid, "script_text": {"untrusted": "object"}},
        {**valid, "title": ["unexpected"]},
        {**valid, "body_text": 123},
        {**valid, "final_url": {"host": "example.org"}},
        {**valid, "script_text_truncated": "false"},
        {**valid, "meta_refresh": {"content": "malformed"}},
    ]
    for sample in malformed_samples:
        findings, signals = assess_snapshot(sample, "https://example.org/")
        assert signals["snapshot_malformed"] is True, sample
        assert any(item["code"] == "dynamic_snapshot_schema_anomaly" for item in findings), sample


def test_dynamic_detector_accepts_complete_well_typed_snapshot():
    from app.main import assess_snapshot

    findings, signals = assess_snapshot({
        "final_url": "https://example.org/",
        "title": "Example",
        "body_text": "Welcome",
        "forms": [{"action": "https://example.org/login", "method": "post", "password_fields": 1}],
        "iframes": [{"hidden": False, "external": False}],
        "script_text": "",
        "script_text_truncated": False,
        "meta_refresh": None,
    }, "https://example.org/")
    assert signals["snapshot_malformed"] is False
    assert signals["password_fields"] == 1
    assert not any(item["code"] == "dynamic_snapshot_schema_anomaly" for item in findings)

def test_request_policy_blocks_form_posts_and_active_resources():
    assert request_policy("GET", "document")[0] is True
    assert request_policy("GET", "script")[0] is True
    assert request_policy("POST", "fetch")[0] is False
    assert request_policy("DELETE", "xhr")[0] is False
    assert request_policy("GET", "image")[0] is False
    assert request_policy("GET", "websocket")[0] is False



def test_rejects_common_api_key_placeholders():
    for value in (
        "",
        "short",
        "REPLACE_WITH_AT_LEAST_48_RANDOM_BYTES",
        "change_me_but_make_this_string_long_enough_123456",
        "YOUR_API_KEY_012345678901234567890123456789",
    ):
        try:
            validate_api_key(value)
            assert False, f"expected reject: {value!r}"
        except RuntimeError:
            pass


def test_accepts_long_non_template_api_key():
    key = "a" * 48
    assert validate_api_key(f"  {key}  ") == key


def test_only_main_frame_navigation_is_added_to_redirect_chain():
    class FakeRequest:
        def __init__(self, frame, is_navigation=True):
            self.frame = frame
            self._is_navigation = is_navigation

        def is_navigation_request(self):
            return self._is_navigation

    main = object()
    iframe = object()
    assert is_main_frame_navigation(FakeRequest(main), main) is True
    assert is_main_frame_navigation(FakeRequest(iframe), main) is False
    assert is_main_frame_navigation(FakeRequest(main, False), main) is False


def test_blocked_request_diagnostics_are_bounded():
    state = {"blocked": []}
    for i in range(MAX_BLOCKED_RECORDS + 25):
        _record_block(state, f"reason-{i}", "document")
    assert len(state["blocked"]) == MAX_BLOCKED_RECORDS


def test_browser_session_slots_reject_excess_concurrent_work():
    acquired = 0
    try:
        while session_slots.acquire(blocking=False):
            acquired += 1
        assert acquired == 2
        assert session_slots.acquire(blocking=False) is False
    finally:
        for _ in range(acquired):
            session_slots.release()



def test_dynamic_detector_flags_https_password_form_submitted_to_http_on_same_host():
    findings, signals = assess_snapshot({
        "final_url": "https://login.example.org/",
        "forms": [{"action": "http://login.example.org/submit", "method": "post", "password_fields": 1}],
        "iframes": [], "script_text": "", "body_text": "Sign in", "title": "Sign in"
    }, "https://login.example.org/")
    codes = {item["code"] for item in findings}
    assert "dynamic_external_credential_form" in codes
    assert "dynamic_insecure_credential_form" in codes
    assert signals["external_password_forms"] == 1



def test_api_rejects_oversized_request_body_before_url_validation():
    from fastapi.testclient import TestClient

    client = TestClient(app)
    response = client.post(
        "/v1/analyze",
        headers={"Authorization": f"Bearer {os.environ['LINK_SCANNER_API_KEY']}"},
        json={"url": "https://example.org/" + ("a" * MAX_API_BODY_BYTES)},
    )
    assert response.status_code == 413
    assert response.json()["detail"] == "Request body too large"



def test_api_body_middleware_replays_small_json_body():
    from fastapi.testclient import TestClient

    client = TestClient(app)
    response = client.post(
        "/v1/analyze",
        headers={"Authorization": "Bearer invalid-token"},
        json={"url": "https://example.org/"},
    )
    assert response.status_code == 401



def test_api_schema_is_not_exposed():
    from fastapi.testclient import TestClient

    response = TestClient(app).get("/openapi.json")
    assert response.status_code == 404



def test_api_rate_limit_is_shared_per_deployment_key_not_proxy_ip():
    from fastapi.testclient import TestClient

    rate_bucket.clear()
    client = TestClient(app)
    headers = {"Authorization": f"Bearer {os.environ['LINK_SCANNER_API_KEY']}"}
    for _ in range(12):
        response = client.post("/v1/analyze", headers=headers, json={"url": "file:///not-allowed"})
        assert response.status_code == 400
    limited = client.post("/v1/analyze", headers=headers, json={"url": "file:///not-allowed"})
    assert limited.status_code == 429
    rate_bucket.clear()



def test_api_body_limit_also_catches_chunked_requests_without_content_length():
    import asyncio

    sent = []
    messages = [{"type": "http.request", "body": b"x" * (MAX_API_BODY_BYTES + 1), "more_body": False}]

    async def receive():
        return messages.pop(0)

    async def send(message):
        sent.append(message)

    async def run():
        middleware = RequestBodyLimitMiddleware(lambda *_: None)
        scope = {"type": "http", "method": "POST", "path": "/v1/analyze", "headers": []}
        await middleware(scope, receive, send)

    asyncio.run(run())
    start = next(item for item in sent if item["type"] == "http.response.start")
    assert start["status"] == 413


def test_ip_policy_rejects_nat64_and_transition_addresses():
    # NAT64 can translate an IPv6 request into private IPv4 on some networks.
    # 64:ff9b::0808:0808 embeds public DNS, but policy rejects the prefix itself.
    for value in (
        "64:ff9b::7f00:1",
        "64:ff9b::808:808",
        "64:ff9b:1::1",
        "2001:0:4136:e378:8000:63bf:3fff:fdd2",
        "2002:7f00:1::1",
        "::ffff:127.0.0.1",
        "::ffff:10.1.2.3",
        "::808:808",  # deprecated IPv4-compatible form is never public
        "192.0.0.9",
        "192.88.99.1",
    ):
        assert _ip_is_public(value) is False, value


def test_ip_policy_accepts_regular_global_ipv4_and_ipv6():
    for value in ("1.1.1.1", "8.8.8.8", "2606:4700:4700::1111", "2001:4860:4860::8888"):
        assert _ip_is_public(value) is True, value


def test_resolver_rejects_deprecated_ipv4_compatible_ipv6_answer():
    import asyncio

    async def resolver(_host):
        return ["::808:808"]

    try:
        asyncio.run(resolve_public_host("compat.test", resolver=resolver))
        assert False, "deprecated IPv4-compatible IPv6 answer must be rejected"
    except ValueError as exc:
        assert "private/reserved" in str(exc)


def test_resolver_accepts_only_public_dns_answers():
    import asyncio

    async def resolver(_host):
        return ["1.1.1.1", "2606:4700:4700::1111"]

    assert asyncio.run(resolve_public_host("example.test", resolver=resolver)) == [
        "1.1.1.1", "2606:4700:4700::1111"
    ]


def test_resolver_rejects_mixed_public_and_private_dns_answers():
    import asyncio
    from app.main import resolve_public_host

    async def resolver(_host):
        return ["93.184.216.34", "10.0.0.7"]

    try:
        asyncio.run(resolve_public_host("mixed.test", resolver=resolver))
        assert False, "mixed public/private DNS response must be rejected"
    except ValueError as exc:
        assert "private/reserved" in str(exc)


def test_resolver_rejects_nat64_dns_answer_even_when_embedded_ipv4_is_public():
    import asyncio
    from app.main import resolve_public_host

    async def resolver(_host):
        return ["64:ff9b::808:808"]

    try:
        asyncio.run(resolve_public_host("nat64.test", resolver=resolver))
        assert False, "NAT64 answer must be rejected"
    except ValueError as exc:
        assert "private/reserved" in str(exc)


def test_resolver_rejects_empty_and_oversized_answer_sets():
    import asyncio
    from app.main import MAX_DNS_ANSWERS, resolve_public_host

    async def empty(_host):
        return []

    async def too_many(_host):
        return ["1.1.1.1"] * (MAX_DNS_ANSWERS + 1)

    for resolver, message in ((empty, "no public IP"), (too_many, "too many")):
        try:
            asyncio.run(resolve_public_host("answers.test", resolver=resolver))
            assert False, "invalid DNS answer set must be rejected"
        except ValueError as exc:
            assert message in str(exc)


def test_resolver_rejects_invalid_dns_answers():
    import asyncio
    from app.main import resolve_public_host

    async def invalid(_host):
        return ["not-an-ip-address"]

    try:
        asyncio.run(resolve_public_host("invalid.test", resolver=invalid))
        assert False, "invalid DNS answer must be rejected"
    except ValueError as exc:
        assert "invalid DNS address" in str(exc)


def test_resolver_times_out_closed(monkeypatch):
    import asyncio
    import app.main as sandbox_main

    monkeypatch.setattr(sandbox_main, "DNS_RESOLUTION_TIMEOUT_SECONDS", 0.01)

    async def delayed(_host):
        await asyncio.sleep(0.05)
        return ["1.1.1.1"]

    try:
        asyncio.run(sandbox_main.resolve_public_host("slow.test", resolver=delayed))
        assert False, "slow resolver must fail closed"
    except ValueError as exc:
        assert "timed out" in str(exc)



def test_rejects_ascii_control_characters_before_url_parsing():
    for control in ("\n", "\r", "\t", "\x00", "\x1f", "\x7f"):
        try:
            parse_public_http_url(f"https://example.org/{control}path")
            assert False, f"expected control character rejection: {control!r}"
        except ValueError as exc:
            assert "control characters" in str(exc)


def test_body_middleware_times_out_a_slow_chunked_request(monkeypatch):
    import asyncio

    sent = []
    calls = 0

    async def receive():
        nonlocal calls
        calls += 1
        if calls == 1:
            return {"type": "http.request", "body": b'{"url":', "more_body": True}
        await asyncio.sleep(0.05)
        return {"type": "http.request", "body": b'"https://example.org"}', "more_body": False}

    async def send(message):
        sent.append(message)

    async def run():
        middleware = RequestBodyLimitMiddleware(lambda *_: None)
        scope = {"type": "http", "method": "POST", "path": "/v1/analyze", "headers": []}
        await middleware(scope, receive, send)

    monkeypatch.setattr("app.main.MAX_BODY_READ_SECONDS", 0.01)
    asyncio.run(run())
    start = next(item for item in sent if item["type"] == "http.response.start")
    body = next(item for item in sent if item["type"] == "http.response.body")
    assert start["status"] == 408
    assert b"Request body read timed out" in body["body"]


def test_deterministic_url_parser_and_ip_classifier_fuzz_smoke():
    import random
    import string

    rng = random.Random(20261130)
    controls = "\x00\x01\x09\x0a\x0d\x1f\x7f"
    alphabet = string.ascii_letters + string.digits + ":/?#@[]%._-\\" + controls + " \u3002\u200b"
    unexpected = []
    for index in range(12000):
        scheme = rng.choice(("http://", "https://", "HTTP://", "hTTps://", "ftp://", "javascript:", ""))
        host = "".join(rng.choice(alphabet) for _ in range(rng.randrange(0, 55)))
        suffix = rng.choice(("/", "/a?x=y", "#frag", "?file=x.apk", ":443/", ""))
        value = scheme + host + suffix
        try:
            _, parsed_host, port = parse_public_http_url(value)
            assert parsed_host
            assert port in {80, 443, 8080, 8443}
        except ValueError:
            pass
        except Exception as exc:  # unexpected parser faults are failures
            unexpected.append((index, value, type(exc).__name__))
            break
    assert not unexpected, unexpected

    for _ in range(10000):
        ipv4 = ".".join(str(rng.randrange(256)) for _ in range(4))
        ipv6 = ":".join(f"{rng.randrange(65536):x}" for _ in range(8))
        assert isinstance(_ip_is_public(ipv4), bool)
        assert isinstance(_ip_is_public(ipv6), bool)


class _FakeBrowserRequest:
    def __init__(self, *, url, method="GET", resource_type="document", frame=None, navigation=True):
        self.url = url
        self.method = method
        self.resource_type = resource_type
        self.frame = frame
        self._navigation = navigation

    def is_navigation_request(self):
        return self._navigation


class _FakeBrowserRoute:
    def __init__(self, request):
        self.request = request
        self.continued = False
        self.aborted = False
        self.abort_reason = None

    async def continue_(self):
        self.continued = True

    async def abort(self, reason):
        self.aborted = True
        self.abort_reason = reason



def test_guarded_route_blocks_non_get_before_dns(monkeypatch):
    import asyncio
    import app.main as sandbox_main

    async def must_not_resolve(_host):
        raise AssertionError("non-GET request must be blocked before DNS")

    monkeypatch.setattr(sandbox_main, "resolve_public_host", must_not_resolve)
    route = _FakeBrowserRoute(_FakeBrowserRequest(url="https://example.org/submit", method="POST", resource_type="fetch"))
    state = {"request_count": 0, "blocked": [], "navigation_urls": [], "main_frame": object()}
    asyncio.run(sandbox_main._guarded_request(route, state))
    assert route.aborted is True
    assert route.continued is False
    assert state["blocked"][0]["reason"] == "non_read_method"


def test_guarded_route_rejects_localhost_before_dns(monkeypatch):
    import asyncio
    import app.main as sandbox_main

    async def must_not_resolve(_host):
        raise AssertionError("localhost must be rejected before DNS")

    monkeypatch.setattr(sandbox_main, "resolve_public_host", must_not_resolve)
    route = _FakeBrowserRoute(_FakeBrowserRequest(url="http://localhost/"))
    state = {"request_count": 0, "blocked": [], "navigation_urls": [], "main_frame": object()}
    asyncio.run(sandbox_main._guarded_request(route, state))
    assert route.aborted is True
    assert route.continued is False
    assert "Local hostnames" in state["blocked"][0]["reason"]


def test_guarded_route_allows_public_main_frame_get_and_records_navigation(monkeypatch):
    import asyncio
    import app.main as sandbox_main

    async def public_dns(host):
        assert host == "example.org"
        return ["93.184.216.34"]

    monkeypatch.setattr(sandbox_main, "resolve_public_host", public_dns)
    main_frame = object()
    route = _FakeBrowserRoute(_FakeBrowserRequest(url="https://example.org/start", frame=main_frame))
    state = {"request_count": 0, "blocked": [], "navigation_urls": [], "main_frame": main_frame, "origin": sandbox_main.normalized_origin("https://example.org/")}
    asyncio.run(sandbox_main._guarded_request(route, state))
    assert route.continued is True
    assert route.aborted is False
    assert state["navigation_urls"] == ["https://example.org/start"]


def test_guarded_route_does_not_add_iframe_to_main_redirect_chain(monkeypatch):
    import asyncio
    import app.main as sandbox_main

    async def public_dns(_host):
        return ["93.184.216.34"]

    monkeypatch.setattr(sandbox_main, "resolve_public_host", public_dns)
    main_frame, child_frame = object(), object()
    route = _FakeBrowserRoute(_FakeBrowserRequest(url="https://example.org/frame", frame=child_frame))
    state = {"request_count": 0, "blocked": [], "navigation_urls": [], "main_frame": main_frame, "origin": sandbox_main.normalized_origin("https://example.org/")}
    asyncio.run(sandbox_main._guarded_request(route, state))
    assert route.continued is True
    assert state["navigation_urls"] == []


def test_guarded_route_enforces_request_count_limit(monkeypatch):
    import asyncio
    import app.main as sandbox_main

    async def must_not_resolve(_host):
        raise AssertionError("request-count limit must be checked before DNS")

    monkeypatch.setattr(sandbox_main, "resolve_public_host", must_not_resolve)
    route = _FakeBrowserRoute(_FakeBrowserRequest(url="https://example.org/"))
    state = {
        "request_count": sandbox_main.MAX_REQUESTS,
        "blocked": [],
        "navigation_urls": [],
        "main_frame": object(),
    }
    asyncio.run(sandbox_main._guarded_request(route, state))
    assert route.aborted is True
    assert state["blocked"][0]["reason"] == "request_limit"


def test_api_rejects_missing_bearer_token_before_dns_or_browser(monkeypatch):
    from fastapi.testclient import TestClient
    import app.main as sandbox_main

    async def must_not_resolve(_host):
        raise AssertionError("missing authorization must be rejected before DNS")

    monkeypatch.setattr(sandbox_main, "resolve_public_host", must_not_resolve)
    rate_bucket.clear()
    response = TestClient(app).post("/v1/analyze", json={"url": "https://example.org/"})
    assert response.status_code == 401
    assert response.json()["detail"] == "Unauthorized"


def test_api_rejects_localhost_before_browser(monkeypatch):
    from fastapi.testclient import TestClient
    import app.main as sandbox_main

    async def must_not_resolve(_host):
        raise AssertionError("localhost must be rejected before DNS")

    monkeypatch.setattr(sandbox_main, "resolve_public_host", must_not_resolve)
    rate_bucket.clear()
    response = TestClient(app).post(
        "/v1/analyze",
        headers={"Authorization": f"Bearer {os.environ['LINK_SCANNER_API_KEY']}"},
        json={"url": "http://localhost/"},
    )
    assert response.status_code == 400
    assert "Local hostnames" in response.json()["detail"]


def test_api_returns_busy_without_queueing_when_both_slots_are_taken(monkeypatch):
    from fastapi.testclient import TestClient
    import app.main as sandbox_main

    async def public_dns(_host):
        return ["93.184.216.34"]

    monkeypatch.setattr(sandbox_main, "resolve_public_host", public_dns)
    rate_bucket.clear()
    acquired = 0
    try:
        while sandbox_main.session_slots.acquire(blocking=False):
            acquired += 1
        assert acquired == sandbox_main.MAX_CONCURRENT_SESSIONS
        response = TestClient(app).post(
            "/v1/analyze",
            headers={"Authorization": f"Bearer {os.environ['LINK_SCANNER_API_KEY']}"},
            json={"url": "https://example.org/"},
        )
        assert response.status_code == 429
        assert response.json()["detail"] == "Sandbox is busy; retry later"
    finally:
        for _ in range(acquired):
            sandbox_main.session_slots.release()


def test_api_success_path_returns_sandbox_result_and_releases_slot(monkeypatch):
    from fastapi.testclient import TestClient
    import app.main as sandbox_main

    async def public_dns(_host):
        return ["93.184.216.34"]

    async def fake_browser(url):
        return {"analysis_status": "completed", "requested_url": url}

    monkeypatch.setattr(sandbox_main, "resolve_public_host", public_dns)
    monkeypatch.setattr(sandbox_main, "_run_chromium", fake_browser)
    rate_bucket.clear()
    response = TestClient(app).post(
        "/v1/analyze",
        headers={"Authorization": f"Bearer {os.environ['LINK_SCANNER_API_KEY']}"},
        json={"url": "https://example.org/"},
    )
    assert response.status_code == 200
    assert response.json()["analysis_status"] == "completed"
    assert response.json()["requested_url"] == "https://example.org/"
    assert sandbox_main.session_slots.acquire(blocking=False) is True
    sandbox_main.session_slots.release()


def test_same_origin_normalization_canonicalizes_default_ports_and_root_dot():
    expected = normalized_origin("https://Example.ORG./")
    assert expected == ("https", "example.org", 443)
    assert is_same_origin("https://example.org:443/assets/app.js", expected) is True
    assert is_same_origin("https://example.org:444/assets/app.js", expected) is False
    assert is_same_origin("http://example.org/assets/app.js", expected) is False
    assert is_same_origin("https://cdn.example.org/assets/app.js", expected) is False
    assert is_same_origin("javascript:alert(1)", expected) is False


def test_cross_origin_browser_request_is_aborted_before_dns(monkeypatch):
    import asyncio
    import app.main as main

    resolver_calls = []

    async def resolver(_host):
        resolver_calls.append(_host)
        return ["1.1.1.1"]

    monkeypatch.setattr(main, "resolve_public_host", resolver)

    class FakeRequest:
        method = "GET"
        resource_type = "script"
        url = "https://cdn.attacker.example/steal.js?target=secret"

    class FakeRoute:
        request = FakeRequest()
        aborted = None
        continued = False

        async def abort(self, reason):
            self.aborted = reason

        async def continue_(self):
            self.continued = True

    route = FakeRoute()
    state = {
        "request_count": 0, "blocked": [], "navigation_urls": [],
        "main_frame": None, "origin": normalized_origin("https://example.org/"),
        "cross_origin_blocked_count": 0,
    }
    asyncio.run(_guarded_request(route, state))

    assert route.aborted == "blockedbyclient"
    assert route.continued is False
    assert resolver_calls == []  # no DNS request and no connection attempt to the third party
    assert state["cross_origin_blocked_count"] == 1
    assert state["blocked"][0]["reason"] == "cross_origin_request"


def test_same_origin_browser_request_passes_origin_guard_and_is_dns_checked(monkeypatch):
    import asyncio
    import app.main as main

    resolver_calls = []

    async def resolver(host):
        resolver_calls.append(host)
        return ["1.1.1.1"]

    monkeypatch.setattr(main, "resolve_public_host", resolver)

    class FakeRequest:
        method = "GET"
        resource_type = "script"
        url = "https://example.org/static/app.js"

    class FakeRoute:
        request = FakeRequest()
        aborted = None
        continued = False

        async def abort(self, reason):
            self.aborted = reason

        async def continue_(self):
            self.continued = True

    route = FakeRoute()
    state = {
        "request_count": 0, "blocked": [], "navigation_urls": [],
        "main_frame": None, "origin": normalized_origin("https://example.org/"),
        "cross_origin_blocked_count": 0,
    }
    asyncio.run(_guarded_request(route, state))

    assert route.aborted is None
    assert route.continued is True
    assert resolver_calls == ["example.org"]
    assert state["cross_origin_blocked_count"] == 0


def test_api_throttles_invalid_bearer_tokens_and_valid_token_is_not_locked_out():
    from fastapi.testclient import TestClient

    auth_failure_bucket.clear()
    rate_bucket.clear()
    client = TestClient(app)
    try:
        for _ in range(MAX_AUTH_FAILURES):
            response = client.post("/v1/analyze", headers={"Authorization": "Bearer wrong-token"}, json={"url": "https://example.org/"})
            assert response.status_code == 401
        limited = client.post("/v1/analyze", headers={"Authorization": "Bearer wrong-token"}, json={"url": "https://example.org/"})
        assert limited.status_code == 429
        # Authentication failures cannot lock out a caller with the configured key.
        valid = client.post(
            "/v1/analyze",
            headers={"Authorization": f"Bearer {os.environ['LINK_SCANNER_API_KEY']}"},
            json={"url": "file:///not-allowed"},
        )
        assert valid.status_code == 400
    finally:
        auth_failure_bucket.clear()
        rate_bucket.clear()


def test_bearer_parser_handles_non_ascii_and_oversized_values_safely():
    key = os.environ["LINK_SCANNER_API_KEY"]
    assert is_valid_bearer_authorization("Bearer " + ("é" * 40), key) is False
    assert is_valid_bearer_authorization("Bearer " + ("x" * 257), key) is False
    assert is_valid_bearer_authorization(None, key) is False


def test_health_endpoint_reports_hardened_sandbox_version():
    from fastapi.testclient import TestClient
    response = TestClient(app).get("/health")
    assert response.status_code == 200
    assert response.json()["version"] == "1.2.3"


def test_reverse_proxy_example_sets_security_headers_and_hides_server_banner():
    from pathlib import Path
    caddy = (Path(__file__).resolve().parents[1] / "deploy" / "Caddyfile.example").read_text(encoding="utf-8")
    for header in (
        'Strict-Transport-Security "max-age=31536000"',
        'X-Content-Type-Options "nosniff"',
        'X-Frame-Options "DENY"',
        'Referrer-Policy "no-referrer"',
        'Permissions-Policy "camera=(), microphone=(), geolocation=()"',
        "Content-Security-Policy \"default-src 'none'; frame-ancestors 'none'; base-uri 'none'\"",
        '-Server',
    ):
        assert header in caddy
