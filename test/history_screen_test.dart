import 'package:cobra_shield/screens/history_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('history URL reconstruction', () {
    test('brackets IPv6 literals in HTTP authority', () {
      expect(
        historyUrlForRescan('2001:db8::1'),
        'https://[2001:db8::1]',
      );
    });

    test('does not double-bracket an already bracketed IPv6 host', () {
      expect(
        historyUrlForRescan('[2001:db8::1]'),
        'https://[2001:db8::1]',
      );
    });

    test('keeps DNS names and stored full URLs compatible', () {
      expect(
        historyUrlForRescan('login.example.com'),
        'https://login.example.com',
      );
      expect(
        historyUrlForRescan('http://login.example.com/path'),
        'http://login.example.com/path',
      );
    });

    test('empty host returns empty URL', () {
      expect(historyUrlForRescan('  '), isEmpty);
    });
  });
}
