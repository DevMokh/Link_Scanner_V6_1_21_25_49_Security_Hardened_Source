from __future__ import annotations

import sys
from pathlib import Path

import pytest

# Make the repository-root scripts namespace importable when pytest is invoked
# from the sandbox_service workflow working directory.
ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from scripts import import_threat_feeds


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        ("https://phish.example/login", "https://phish.example/login"),
        ("http://phish.example:8088/a", "http://phish.example:8088/a"),
        ("https://user:pass@phish.example/login", None),
        ("https://phish.example:0/login", None),
        ("https://phish.example:65536/login", None),
        ("https://phish.example:not-a-port/login", None),
        ("javascript:alert(1)", None),
        ("https://phish.example/a b", None),
        ("", None),
    ],
)
def test_valid_url_rejects_malformed_or_credentialed_indicators(
    value: str, expected: str | None
) -> None:
    assert import_threat_feeds.valid_url(value) == expected


def test_openphish_is_disabled_without_written_permission(
    monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    monkeypatch.delenv("OPENPHISH_WRITTEN_PERMISSION_CONFIRMED", raising=False)
    monkeypatch.delenv("URLHAUS_AUTH_KEY", raising=False)
    fetched: list[str] = []

    def fake_fetch(url: str) -> str:
        fetched.append(url)
        return "https://phish.example/login\\n"

    monkeypatch.setattr(import_threat_feeds, "fetch_text", fake_fetch)

    with pytest.raises(RuntimeError, match="All threat feeds failed"):
        import_threat_feeds.collect()

    captured = capsys.readouterr()
    assert fetched == []
    assert "OpenPhish disabled until written permission" in captured.err


def test_urlhaus_auth_key_is_never_written_to_ci_logs(
    monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    secret = "urlhaus-auth-key-that-must-not-appear-in-logs"
    monkeypatch.setenv("URLHAUS_AUTH_KEY", secret)
    monkeypatch.setenv("OPENPHISH_WRITTEN_PERMISSION_CONFIRMED", "yes")

    def fake_fetch(url: str) -> str:
        if url in import_threat_feeds.OPENPHISH_URLS:
            return "https://phish.example/login\n"
        # urllib exceptions can echo the full URL, including the key embedded
        # in URLhaus's authenticated export path.
        raise OSError(f"connection failed for {url}")

    monkeypatch.setattr(import_threat_feeds, "fetch_text", fake_fetch)

    indicators = import_threat_feeds.collect()
    captured = capsys.readouterr()

    assert "https://phish.example/login" in indicators
    assert secret not in captured.out
    assert secret not in captured.err
    assert "URLhaus feed unavailable (OSError)" in captured.err
