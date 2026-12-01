import 'package:cobra_shield/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final time = DateTime.utc(2026, 12, 1, 2, 30);

  HistoryItem item({required int score, required Verdict verdict}) =>
      HistoryItem(
        id: 42,
        kind: ScanKind.url,
        title: 'example.org',
        score: score,
        time: time,
        scanVerdict: verdict,
      );

  test('history round-trip preserves a completed clean scan at score zero', () {
    final restored = HistoryItem.fromJson(
      item(score: 0, verdict: Verdict.noIndicators).toJson(),
    );

    expect(restored.score, 0);
    expect(restored.verdict, Verdict.noIndicators);
    expect(restored.hasFinalScore, isTrue);
  });

  test('history round-trip preserves partial status separately from score', () {
    final restored = HistoryItem.fromJson(
      item(score: 0, verdict: Verdict.partialScan).toJson(),
    );

    expect(restored.score, 0);
    expect(restored.verdict, Verdict.partialScan);
    expect(restored.hasFinalScore, isFalse);
  });

  test('legacy zero-score records are conservative, never silently clean', () {
    final restored = HistoryItem.fromJson({
      'id': 7,
      'k': 0,
      't': 'legacy.example',
      's': 0,
      'ms': time.millisecondsSinceEpoch,
    });

    expect(restored.verdict, Verdict.partialScan);
    expect(restored.hasFinalScore, isFalse);
  });

  test('legacy suspicious scores retain a suspicious classification', () {
    final restored = HistoryItem.fromJson({
      'id': 8,
      'k': 1,
      't': 'suspicious.example',
      's': 72,
      'ms': time.millisecondsSinceEpoch,
    });

    expect(restored.verdict, Verdict.suspicious);
    expect(restored.hasFinalScore, isTrue);
  });

  test('unknown persisted verdicts fall back conservatively', () {
    final restored = HistoryItem.fromJson({
      'id': 9,
      'k': 0,
      't': 'unknown.example',
      's': 0,
      'v': 'future_unknown_state',
      'ms': time.millisecondsSinceEpoch,
    });

    expect(restored.verdict, Verdict.partialScan);
    expect(restored.hasFinalScore, isFalse);
  });
}
