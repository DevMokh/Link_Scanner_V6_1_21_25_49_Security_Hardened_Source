import 'dart:io';

import 'package:cobra_shield/services/firestore_threat_lookup.dart';
import 'package:cobra_shield/services/online_intel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('URL fingerprints are stable lowercase SHA-256 identifiers', () {
    final first = FirestoreThreatLookup.fingerprintForUrl(
      'https://example.test/path?x=1',
    );
    final second = FirestoreThreatLookup.fingerprintForUrl(
      'https://example.test/path?x=1',
    );

    expect(first, second);
    expect(first, matches(RegExp(r'^[a-f0-9]{64}$')));
  });

  test('fingerprint input trims surrounding whitespace only', () {
    expect(
      FirestoreThreatLookup.fingerprintForUrl(' https://example.test/ '),
      FirestoreThreatLookup.fingerprintForUrl('https://example.test/'),
    );
  });

  test(
    'does not require Firebase native services on non-Android test hosts',
    () async {
      if (Platform.isAndroid) return;

      final result = await FirestoreThreatLookup.inspect(
        'https://example.test/',
      );

      expect(result.status, IntelStatus.notConfigured);
      expect(result.message, contains('لم يتم التحقق'));
    },
  );
}
