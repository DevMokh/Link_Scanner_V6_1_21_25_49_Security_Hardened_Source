import 'package:cobra_shield/core/models.dart';
import 'package:cobra_shield/services/url_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Query privacy regressions', () {
    test('does not classify URL user-info as an email address', () {
      final result = UrlAnalyzer.analyze(
        'https://safe.example/redirect?url=https%3A%2F%2Fpaypal.com%40evil.example%2Flogin',
      );

      expect(
        result.findings.any((finding) => finding.code == 'email_in_query'),
        isFalse,
      );
      expect(result.toReport(), isNot(contains('عنوان بريد إلكتروني داخل استعلام الرابط')));
    });

    test('detects a plain email value without disclosing it in the finding', () {
      const email = 'user@example.com';
      final result = UrlAnalyzer.analyze(
        'https://safe.example/?contact=user%40example.com',
      );
      final finding = result.findings.firstWhere(
        (item) => item.code == 'email_in_query',
      );

      expect(finding.detail, contains('يبدو أن أحد معاملات الرابط'));
      expect(finding.detail, isNot(contains(email)));
      expect(result.toReport(), isNot(contains(email)));
    });

    test('recognizes email-specific parameter names without revealing values', () {
      const email = 'person@example.com';
      final result = UrlAnalyzer.analyze(
        'https://safe.example/?email=person%40example.com',
      );

      expect(
        result.findings.any((finding) => finding.code == 'email_in_query'),
        isTrue,
      );
      expect(result.toReport(), isNot(contains(email)));
    });
  });

  group('Encoded path traversal visibility', () {
    test('reports double-encoded parent segments as informational only', () {
      final result = UrlAnalyzer.analyze(
        'https://example.com/%252e%252e/%252e%252e/login',
      );
      final finding = result.findings.firstWhere(
        (item) => item.code == 'path_traversal_segments',
      );

      expect(finding.points, 0);
      expect(finding.severity, Severity.info);
      expect(finding.detail, contains('لا يثبت الوصول إلى ملفات'));
    });

    test('does not treat three dots as a parent-directory segment', () {
      final result = UrlAnalyzer.analyze(
        'https://example.com/files/.../index.html',
      );

      expect(
        result.findings.any((finding) => finding.code == 'path_traversal_segments'),
        isFalse,
      );
    });
  });

  group('IDN human-readable reports', () {
    test('shows the Unicode host when input uses Punycode', () {
      final report = UrlAnalyzer.analyze(
        'https://xn--80ak6aa92e.com/login',
      ).toReport();

      expect(report, contains('المضيف (Hostname): xn--80ak6aa92e.com'));
      expect(report, contains('المضيف (Unicode): аррӏе.com'));
    });

    test('shows the ASCII/Punycode host when input uses Unicode', () {
      final report = UrlAnalyzer.analyze(
        'https://аррӏе.com/login',
      ).toReport();

      expect(report, contains('المضيف (Hostname): аррӏе.com'));
      expect(report, contains('المضيف (Punycode): xn--80ak6aa92e.com'));
    });
  });
}
