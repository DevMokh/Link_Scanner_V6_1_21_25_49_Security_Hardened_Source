#!/usr/bin/env python3
"""Import trusted public threat feeds into Firestore. Server-side only.

Document ID contract MUST stay identical to the Android client:
sha256(UTF-8(url.strip())). Raw URLs are deliberately not stored.
"""
from __future__ import annotations

import csv
import hashlib
import io
import json
import os
import sys
from datetime import datetime, timedelta, timezone
from urllib.request import Request, urlopen
from urllib.parse import urlsplit

OPENPHISH_URLS = (
    "https://openphish.com/feed.txt",
    "https://raw.githubusercontent.com/openphish/public_feed/main/feed.txt",
)
URLHAUS_EXPORT = "https://urlhaus-api.abuse.ch/v2/files/exports/{auth_key}/recent.csv"
MAX_FEED_BYTES = 20 * 1024 * 1024
MAX_URL_LENGTH = 8192
BATCH_SIZE = 400


def fetch_text(url: str) -> str:
    request = Request(url, headers={"User-Agent": "LinkScanner-ThreatFeed/1.1"})
    with urlopen(request, timeout=45) as response:
        raw = response.read(MAX_FEED_BYTES + 1)
    if len(raw) > MAX_FEED_BYTES:
        raise RuntimeError(f"Feed exceeded {MAX_FEED_BYTES} bytes")
    return raw.decode("utf-8-sig", errors="replace")


def valid_url(value: str) -> str | None:
    url = value.strip()
    if not url or len(url) > MAX_URL_LENGTH:
        return None
    try:
        parsed = urlsplit(url)
        if parsed.scheme.lower() not in ("http", "https") or not parsed.hostname:
            return None
        if parsed.username is not None or parsed.password is not None:
            return None
        # Accessing .port validates malformed and out-of-range ports.
        # Feed ingestion keeps valid non-default ports as threat indicators;
        # the app's stricter network policy is enforced separately at connect time.
        port = parsed.port
        if port is not None and not 1 <= port <= 65535:
            return None
        if any(ord(ch) < 32 or ch.isspace() for ch in url):
            return None
        return url
    except ValueError:
        return None


def collect() -> dict[str, dict]:
    items: dict[str, dict] = {}
    now = datetime.now(timezone.utc)
    successful_sources: list[str] = []
    errors: list[str] = []

    # OpenPhish Community Feed terms restrict product development,
    # customer protection, and redistribution without prior written consent.
    # Keep it disabled unless the repository owner has obtained that consent.
    openphish_permission = os.environ.get(
        "OPENPHISH_WRITTEN_PERMISSION_CONFIRMED", ""
    ).strip().lower()
    if openphish_permission in {"1", "true", "yes"}:
        openphish_text = None
        for feed_url in OPENPHISH_URLS:
            try:
                openphish_text = fetch_text(feed_url)
                if openphish_text.strip():
                    successful_sources.append("OpenPhish Community Feed")
                    break
            except Exception as exc:
                # Avoid dumping remote exception payloads into CI logs.
                errors.append(
                    f"OpenPhish endpoint failed ({feed_url}): {type(exc).__name__}"
                )
        if openphish_text:
            for line in openphish_text.splitlines():
                url = valid_url(line)
                if url:
                    items[url] = {
                        "source": "OpenPhish Community Feed",
                        "threatType": "phishing",
                        "confidence": 0.90,
                        "expiresAt": now + timedelta(days=3),
                    }
        else:
            print("WARNING: OpenPhish feed unavailable.", file=sys.stderr)
    else:
        print(
            "WARNING: OpenPhish disabled until written permission explicitly "
            "allows product use and redistribution.",
            file=sys.stderr,
        )

    # URLhaus retired its unauthenticated CSV download. Its current export
    # requires a free abuse.ch Auth-Key stored separately in GitHub Secrets.
    urlhaus_key = os.environ.get("URLHAUS_AUTH_KEY", "").strip()
    if not urlhaus_key:
        print(
            "WARNING: URLhaus skipped: add the separate GitHub secret "
            "URLHAUS_AUTH_KEY to enable this source.",
            file=sys.stderr,
        )
    else:
        try:
            urlhaus_text = fetch_text(URLHAUS_EXPORT.format(auth_key=urlhaus_key))
            csv_text = "\n".join(
                line for line in urlhaus_text.splitlines()
                if line.strip() and not line.lstrip().startswith("#")
            )
            reader = csv.DictReader(io.StringIO(csv_text))
            count_before = len(items)
            for row in reader:
                url = valid_url(row.get("url", ""))
                if not url:
                    continue
                items[url] = {
                    "source": "abuse.ch URLhaus",
                    "threatType": "malware",
                    "confidence": 0.95,
                    "expiresAt": now + timedelta(days=7),
                }
            successful_sources.append("abuse.ch URLhaus")
            print(
                f"URLhaus parsed {len(items) - count_before} new unique URLs "
                "(including overlaps may be fewer)."
            )
        except Exception as exc:
            # The Auth-Key is embedded in the URL path; never print the
            # exception text because urllib errors may echo the full URL.
            safe_error = type(exc).__name__
            errors.append(f"URLhaus feed failed ({safe_error})")
            print(f"WARNING: URLhaus feed unavailable ({safe_error}).", file=sys.stderr)

    if not successful_sources:
        details = "; ".join(errors) if errors else "No feed returned data."
        raise RuntimeError(f"All threat feeds failed. {details}")
    if not items:
        raise RuntimeError("Threat feeds responded, but no valid URLs were collected.")

    print(
        "Feed collection summary: "
        + ", ".join(successful_sources)
        + f"; unique indicators={len(items)}"
    )
    return items


def main() -> int:
    secret = os.environ.get("FIREBASE_SERVICE_ACCOUNT_JSON", "").strip()
    if not secret:
        print("ERROR: GitHub secret FIREBASE_SERVICE_ACCOUNT_JSON is missing.", file=sys.stderr)
        return 2

    try:
        service_account = json.loads(secret)
        from firebase_admin import credentials, firestore, initialize_app
        initialize_app(credentials.Certificate(service_account))
        db = firestore.client()
    except Exception as exc:
        # SDK exceptions can contain request metadata; keep CI logs secret-safe.
        print(f"ERROR: Firebase initialization failed ({type(exc).__name__}).", file=sys.stderr)
        return 1

    try:
        indicators = collect()
    except Exception as exc:
        print(f"ERROR: threat feed collection failed: {exc}", file=sys.stderr)
        return 1

    now = datetime.now(timezone.utc)
    batch = db.batch()
    pending = 0
    written = 0
    for url, item in indicators.items():
        doc_id = hashlib.sha256(url.strip().encode("utf-8")).hexdigest()
        ref = db.collection("threat_indicators").document(doc_id)
        payload = {
            "active": True,
            "expiresAt": item["expiresAt"],
            "confidence": item["confidence"],
            "source": item["source"],
            "threatType": item["threatType"],
            "lastSeenAt": firestore.SERVER_TIMESTAMP,
        }
        batch.set(ref, payload, merge=True)
        pending += 1
        if pending >= BATCH_SIZE:
            batch.commit()
            written += pending
            batch = db.batch()
            pending = 0
    if pending:
        batch.commit()
        written += pending

    print(json.dumps({
        "unique_urls": len(indicators),
        "written_documents": written,
        "collection": "threat_indicators",
        "sources": sorted({item["source"] for item in indicators.values()}),
        "raw_urls_stored": False,
        "finished_at": now.isoformat(),
    }, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
