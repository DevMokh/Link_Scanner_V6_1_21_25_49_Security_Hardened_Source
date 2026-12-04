#!/usr/bin/env bash
# يتحقق من سلامة AAB وتوقيعه وبيانات التطبيق وtarget SDK قبل رفعه إلى Google Play.
# usage: verify_aab.sh <aab> <versionName> <versionCode> <applicationId> <targetSdk> <bundletool.jar>
set -euo pipefail

aab="${1:?missing AAB path}"
want_name="${2:?missing versionName}"
want_code="${3:?missing versionCode}"
want_package="${4:?missing applicationId}"
want_target_sdk="${5:?missing targetSdk}"
bundletool="${6:?missing bundletool jar}"

fail() { echo "::error::verify_aab: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }

[ -s "$aab" ] || fail "AAB is missing or empty: $aab"
[ -s "$bundletool" ] || fail "pinned bundletool jar is missing: $bundletool"
size=$(stat -c %s "$aab")
[ "$size" -ge 1000000 ] || fail "AAB is suspiciously small ($size bytes)"
ok "AAB exists ($size bytes)"

unzip -tq "$aab" >/dev/null || fail "AAB ZIP integrity check failed"
entries=$(unzip -Z1 "$aab")
for entry in BundleConfig.pb base/manifest/AndroidManifest.xml; do
  grep -qxF -- "$entry" <<< "$entries" || fail "missing AAB entry: $entry"
done
ok "AAB structure"

# Bundletool is pinned and checksum-verified by the workflow before this script runs.
java -jar "$bundletool" validate --bundle="$aab"
manifest=$(mktemp)
signature_log=$(mktemp)
trap 'rm -f "$manifest" "$signature_log"' EXIT
java -jar "$bundletool" dump manifest --bundle="$aab" --module=base > "$manifest"

grep -Fq "package=\"$want_package\"" "$manifest" || fail "applicationId mismatch or missing package: $want_package"
grep -Fq "versionName=\"$want_name\"" "$manifest" || fail "versionName mismatch: expected $want_name"
grep -Fq "versionCode=\"$want_code\"" "$manifest" || fail "versionCode mismatch: expected $want_code"
grep -Fq "targetSdkVersion=\"$want_target_sdk\"" "$manifest" || fail "targetSdkVersion must be $want_target_sdk"
if grep -Eq 'android:debuggable="true"|debuggable="true"' "$manifest"; then
  fail "release AAB is marked debuggable"
fi
ok "manifest: $want_package $want_name+$want_code targetSdk=$want_target_sdk"

# jarsigner verifies the JAR signature used by Android App Bundles; apksigner is not applicable to AAB.
if ! jarsigner -verify -verbose -certs "$aab" >"$signature_log" 2>&1; then
  cat "$signature_log" >&2
  fail "AAB signature verification failed"
fi
keytool -printcert -jarfile "$aab" >/dev/null 2>&1 || fail "AAB signing certificate is missing or unreadable"
ok "AAB upload-key signature verifies"

sha=$(sha256sum "$aab" | cut -d' ' -f1)
echo "sha256: $sha"
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### Google Play Android App Bundle"
    echo ""
    echo "- file: `$(basename "$aab")` ($size bytes)"
    echo "- package: `$want_package`"
    echo "- version: $want_name+$want_code"
    echo "- target SDK: $want_target_sdk"
    echo "- SHA-256: `$sha`"
  } >> "$GITHUB_STEP_SUMMARY"
fi
echo "verify_aab: ALL CHECKS PASSED"
