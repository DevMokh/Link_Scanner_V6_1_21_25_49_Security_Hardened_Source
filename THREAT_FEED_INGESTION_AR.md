# Firestore threat-feed ingestion

This server-side importer feeds the existing Android lookup contract in
`lib/services/firestore_threat_lookup.dart`.

## Sources and usage permissions
- **OpenPhish Community Feed is disabled by default.** Its current terms limit free use to personal, academic, or independent research, prohibit use for product development/customer protection without prior written consent, and prohibit redistribution of feed information to third parties without written permission. Do not enable it for this app unless that written permission explicitly covers product use and redistribution.
- abuse.ch URLhaus recent CSV: malware-distribution URLs. Its Community API requires a free Auth-Key and is subject to fair-use limits for non-commercial/non-profit purposes; commercial or for-profit use may require a paid subscription. Review the current terms before enabling this source.

The importer validates HTTP(S) URLs, trims surrounding whitespace only,
deduplicates exact URL strings, and writes document IDs as
`sha256(UTF-8(url.trim()))`. This must remain byte-for-byte compatible with
the Android client. Raw URLs are not stored in Firestore.

Each document contains `active`, `expiresAt`, `confidence`, `source`,
`threatType`, `lastSeenAt`. Imports use 400-document
batches and merge writes. OpenPhish indicators expire after 3 days; URLhaus
indicators expire after 7 days. These are feed freshness windows, not a claim
that a threat is harmless after expiry.

## One-time GitHub setup
1. In Firebase Console, create a dedicated service account with only the
   minimum Firestore write permissions needed for this project. Do not use
   the Android client API key or put a service-account JSON file in Git.
2. In GitHub repository Settings -> Secrets and variables -> Actions, add
   repository secret `FIREBASE_SERVICE_ACCOUNT_JSON` containing the complete
   service-account JSON text.
3. Obtain a free URLhaus Auth-Key from the abuse.ch Authentication Portal and
   add it as repository secret `URLHAUS_AUTH_KEY`. Never paste it into source
   code, workflow YAML, or chat.
4. Only after receiving written permission from OpenPhish that covers product
   use and redistribution, optionally add
   `OPENPHISH_WRITTEN_PERMISSION_CONFIRMED=yes`. This is an owner attestation,
   not a substitute for obtaining that permission.
5. Open Actions -> Update Firestore threat intelligence -> Run workflow.
6. Check the run summary for `unique_urls` and `written_documents`.

The daily schedule is intentionally paused until at least one feed is
appropriately authorized and configured. Manual dispatch fails closed when no
approved feed is available; it does not report a successful empty import.

## Important limitations
- This is a starter feed pipeline, not a million-record guarantee. Actual
  volume depends on source availability and current feed size.
- These feeds provide exact URL indicators. The current Android client hashes
  the complete URL, so a different path/query on the same malicious host will
  not match. Domain-level matching requires a separate, reviewed schema and
  client change; do not silently hash domains as if they were URL hashes.
- A missing match, expired record, unavailable feed, or Firestore error is
  never proof that a URL is safe.
- Review source terms, feed quality, and Firestore billing/quotas before public
  rollout. Enable App Check / Play Integrity and verify Firestore rules in the
  Firebase Console before distribution.
