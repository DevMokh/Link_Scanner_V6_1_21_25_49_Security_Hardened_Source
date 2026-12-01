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

OPENPHISH_URL = "https://openphish.com/feed.txt"
URLHAUS_URL = "https://urlhaus.abuse.ch/downloads/csv_recent/"
MAX_FEED_BYTES = 20 * 1024 * 1024
MAX_URL_LENGTH = 8192
BATCH_SIZE = 400


def fetch_text(url: str) -> str:
    request = Request(url, headers={"User-Agent": "LinkScanner-ThreatFeed/1.0"})
    with urlopen(request, timeout=45) as response:
        raw = response.read(MAX_FEED_BYTES + 1)
    if len(raw) > MAX_FEED_BYTES:
        raise RuntimeError(f"Feed exceeded {MAX_FEED_BYTES} bytes: {url}")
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
        # Reject control characters and whitespace rather than silently changing
        # the value: the client hashes the exact trimmed URL.
        if any(ord(ch) < 32 or ch.isspace() for ch in url):
            return None
        return url
    except ValueError:
        return None


def collect() -> dict[str, dict]:
    items: dict[str, dict] = {}
    now = datetime.now(timezone.utc)

    # OpenPhish community feed: one phishing URL per line.
    openphish = fetch_text(OPENPHISH_URL)
    for line in openphish.splitlines():
        url = valid_url(line)
        if url:
            items[url] = {
                "source": "OpenPhish Community Feed",
                "threatType": "phishing",
                "confidence": 0.90,
                "expiresAt": now + timedelta(days=3),
            }

    # URLhaus recent CSV. Its first line is a comment; DictReader handles
    # the documented CSV header after it is removed.
    urlhaus = fetch_text(URLHAUS_URL)
    csv_text = "\n".join(
        line for line in urlhaus.splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    )
    reader = csv.DictReader(io.StringIO(csv_text))
    for row in reader:
        url = valid_url(row.get("url", ""))
        if not url:
            continue
        threat = (row.get("threat") or "malware").strip().lower()
        items[url] = {
            "source": "abuse.ch URLhaus",
            "threatType": "malware",
            "confidence": 0.95,
            "expiresAt": now + timedelta(days=7),
        }

    return items


def main() -> int:
    secret = os.environ.get("FIREBASE_SERVICE_ACCOUNT_JSON", "").strip()
    if not secret:
        print("ERROR: GitHub secret FIREBASE_SERVICE_ACCOUNT_JSON is missing.", file=sys.stderr)
        return 2

    try:
        from firebase_admin import credentials, firestore, initialize_app
        service_account = json.loads(secret)
        initialize_app(credentials.Certificate(service_account))
        db = firestore.client()
        indicators = collect()
    except Exception as exc:
        print(f"ERROR: feed collection or Firebase initialization failed: {exc}", file=sys.stderr)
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
            "firstSeenAt": firestore.SERVER_TIMESTAMP,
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
        "sources": ["OpenPhish Community Feed", "abuse.ch URLhaus"],
        "raw_urls_stored": False,
        "finished_at": now.isoformat(),
    }, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
