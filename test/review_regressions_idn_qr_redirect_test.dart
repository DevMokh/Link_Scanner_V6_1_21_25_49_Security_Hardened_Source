import 'dart:io';

import 'package:cobra_shield/services/advanced_scanner.dart';
import 'package:cobra_shield/services/link_expander.dart';
import 'package:cobra_shield/services/net_guard.dart';
import 'package:cobra_shield/services/qr_analyzer.dart';
import 'package:cobra_shield/services/url_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    NetGuard.allowLoopbackForTesting = false;
    LinkExpander.resolverForTesting = null;
    LinkExpander.securityContextForTesting = null;
  });

  group('Unicode domains remain eligible for protected network checks', () {
    for (final url in <String>[
      'https://bücher.de/',
      'https://مثال.مصر/',
      'https://аррӏе.com/',
    ]) {
      test('builds an ASCII fetch host and is not skipped: $url', () {
        final result = UrlAnalyzer.analyze(url);
        final parts = result.parts;

        expect(parts, isNotNull);
        expect(parts!.asciiHost, contains('xn--'));
        expect(parts.normalizedUrl, contains(parts.asciiHost));
        expect(
          AdvancedScanner.protectiveSkipReason(parts.normalizedUrl, parts.host),
          isNull,
        );
      });
    }

    test('known German IDN is encoded as its canonical Punycode host', () {
      final result = UrlAnalyzer.analyze('https://bücher.de/');
      expect(result.parts?.asciiHost, 'xn--bcher-kva.de');
      expect(result.parts?.normalizedUrl, 'https://xn--bcher-kva.de/');
    });
  });

  group('Dangerous QR schemes are warned about, never exposed as links', () {
    for (final payload in <String>[
      'javascript:alert(document.cookie)',
      'data:text/html;base64,PHNjcmlwdD5hbGVydCgxKTwvc2NyaXB0Pg==',
      'intent://scan/#Intent;scheme=zxing;package=com.evil;end',
      'file:///sdcard/Download/a.apk',
      'vbscript:msgbox(1)',
      'blob:https://example.com/1234',
    ]) {
      test('warns and leaves link null: $payload', () {
        final result = QrAnalyzer.classify(payload);
        expect(result.title, 'رابط خطير');
        expect(result.link, isNull);
        expect(result.note, isNot(contains('لا يوجد رابط')));
      });
    }
  });

  test(
    'known redirect destination is analyzed locally even when destination DNS fails',
    () async {
      NetGuard.allowLoopbackForTesting = true;
      const destination = 'https://paypal.com.account-verify.xyz/login';
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        request.response.statusCode = HttpStatus.found;
        request.response.headers.set(HttpHeaders.locationHeader, destination);
        await request.response.close();
      });

      LinkExpander.resolverForTesting = (host) async {
        if (host == 'short.example.net') {
          return <InternetAddress>[InternetAddress.loopbackIPv4];
        }
        throw const SocketException('simulated destination DNS failure');
      };

      try {
        final expanded = await LinkExpander.expand(
          'http://short.example.net:${server.port}/short',
        );
        expect(expanded.redirected, isTrue);
        expect(expanded.finalUrl, destination);
        expect(expanded.failure, ExpandFailure.dns);
        expect(expanded.error, contains('paypal.com.account-verify.xyz'));

        final finalLocal = AdvancedScanner.analyzeRedirectedDestination(
          expanded,
        );
        expect(finalLocal, isNotNull);
        expect(
          finalLocal!.findings.any(
            (finding) => finding.code == 'brand_impersonation',
          ),
          isTrue,
        );
      } finally {
        await server.close(force: true);
      }
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  test('HEAD rejection never triggers a GET fallback', () async {
    NetGuard.allowLoopbackForTesting = true;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final methods = <String>[];
    server.listen((request) async {
      methods.add(request.method);
      request.response.statusCode = HttpStatus.methodNotAllowed;
      await request.response.close();
    });
    LinkExpander.resolverForTesting = (host) async => <InternetAddress>[
      InternetAddress.loopbackIPv4,
    ];

    try {
      final result = await LinkExpander.expand(
        'http://head-test.example.net:${server.port}/verify?token=once',
      );
      expect(methods, <String>['HEAD']);
      expect(result.failure, ExpandFailure.headRejected);
      expect(result.statusCode, HttpStatus.methodNotAllowed);
      expect(result.redirected, isFalse);
    } finally {
      await server.close(force: true);
    }
  }, timeout: const Timeout(Duration(seconds: 20)));
}
