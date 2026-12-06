import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:cobra_shield/core/models.dart';
import 'package:cobra_shield/services/advanced_scanner.dart';
import 'package:cobra_shield/services/link_expander.dart';
import 'package:cobra_shield/services/net_guard.dart';
import 'package:cobra_shield/services/qr_analyzer.dart';
import 'package:cobra_shield/services/url_analyzer.dart';

void main() {
  tearDown(() {
    NetGuard.allowLoopbackForTesting = false;
    LinkExpander.resolverForTesting = null;
    LinkExpander.securityContextForTesting = null;
  });

  group('Query decoding never aborts URL analysis', () {
    for (final url in <String>[
      'https://example.net/download.php?file=تقرير.pdf',
      'https://example.net/download.php?file=100%',
      'https://example.net/download.php?file=50%zzoff.pdf',
      'https://example.net/?بحث=مصر',
    ]) {
      test('completes safely: $url', () {
        final result = UrlAnalyzer.analyze(url);
        expect(result.state, ScanState.completed, reason: result.issueCode);
        expect(
          result.findings.any((finding) => finding.code == 'analysis_failed'),
          isFalse,
        );
      });
    }
  });

  group('Official PayPal country domains', () {
    for (final url in <String>[
      'https://www.paypal.co.uk/signin',
      'https://www.paypal.de/signin',
    ]) {
      test('is not marked as brand impersonation: $url', () {
        final result = UrlAnalyzer.analyze(url);
        expect(
          result.findings.any(
            (finding) => finding.code == 'brand_impersonation',
          ),
          isFalse,
          reason: 'score=${result.score}',
        );
        expect(result.level, RiskLevel.low);
      });
    }
  });

  group('Common words must not become brand-typo findings', () {
    for (final url in <String>[
      'https://finance.example.org/rates',
      'https://switch-games.example.org/',
      'https://belle-boutique.example.org/',
      'https://adobo-recipes.example.org/',
      'https://revolt-news.example.org/',
      'https://career.example.org/',
    ]) {
      test('does not flag ordinary word: $url', () {
        final result = UrlAnalyzer.analyze(url);
        expect(
          result.findings.any((finding) => finding.code == 'brand_typo'),
          isFalse,
          reason: 'score=${result.score}',
        );
        expect(result.level, RiskLevel.low);
      });
    }
  });

  group('Ambiguous brand names need credential context', () {
    for (final url in <String>[
      'https://apple-pie-recipes.com/gift-guide',
      'https://orange-hotpot.com/menu',
    ]) {
      test('does not infer impersonation from a generic word: $url', () {
        final result = UrlAnalyzer.analyze(url);
        expect(
          result.findings.any(
            (finding) => finding.code == 'brand_impersonation',
          ),
          isFalse,
          reason: 'score=${result.score}',
        );
        expect(result.level, RiskLevel.low);
      });
    }
  });

  group('Unicode domains stay eligible for protected network checks', () {
    for (final url in <String>[
      'https://bücher.de/',
      'https://مثال.مصر/',
      'https://аррӏе.com/',
    ]) {
      test('uses an ASCII fetch host and is not skipped: $url', () {
        final result = UrlAnalyzer.analyze(url);
        final parts = result.parts;
        expect(parts, isNotNull);
        expect(parts!.asciiHost, startsWith('xn--'));
        expect(parts.normalizedUrl, contains(parts.asciiHost));
        expect(
          AdvancedScanner.protectiveSkipReason(parts.normalizedUrl, parts.host),
          isNull,
        );
      });
    }
  });

  group('Dangerous QR schemes are warnings, never links to open', () {
    for (final payload in <String>[
      'javascript:alert(document.cookie)',
      'data:text/html;base64,PHNjcmlwdD5hbGVydCgxKTwvc2NyaXB0Pg==',
      'intent://scan/#Intent;scheme=zxing;package=com.evil;end',
      'file:///sdcard/Download/a.apk',
    ]) {
      test('warns and leaves link null: $payload', () {
        final result = QrAnalyzer.classify(payload);
        expect(result.title, 'رابط خطير');
        expect(result.link, isNull);
        expect(result.note, isNot(contains('لا يوجد رابط')));
      });
    }
  });

  test('redirect destination is analyzed locally even when its DNS fails', () {
    const expand = ExpandResult(
      chain: <String>[
        'https://bit.ly/3xYz12',
        'https://paypal.com.account-verify.xyz/login',
      ],
      error: 'The final destination did not resolve in DNS.',
      failure: ExpandFailure.dns,
    );

    final finalLocal = AdvancedScanner.analyzeRedirectedDestination(expand);
    expect(finalLocal, isNotNull);
    expect(
      finalLocal!.findings.any(
        (finding) => finding.code == 'brand_impersonation',
      ),
      isTrue,
    );
  });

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
  });
}
