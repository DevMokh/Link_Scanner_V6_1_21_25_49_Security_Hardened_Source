import 'dart:convert';

import 'package:cobra_shield/core/models.dart';
import 'package:cobra_shield/services/history_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final store = HistoryStore.instance;

  test(
    'repeated and concurrent loads do not duplicate history entries',
    () async {
      SharedPreferences.setMockInitialValues({
        'cobra.history.v1': jsonEncode([
          {
            'id': 1,
            'k': 0,
            't': 'example.com',
            's': 0,
            'v': 'partialScan',
            'ms': 1,
          },
        ]),
      });

      await Future.wait([store.load(), store.load()]);
      expect(store.items, hasLength(1));
      await store.load();
      expect(store.items, hasLength(1));
      expect(store.items.single.verdict, Verdict.partialScan);

      await store.clear();
    },
  );

  test(
    'partial verdict survives serialization without becoming a clean scan',
    () {
      final item = HistoryItem(
        id: 2,
        kind: ScanKind.url,
        title: 'example.org',
        score: 0,
        time: DateTime.fromMillisecondsSinceEpoch(2),
        scanVerdict: Verdict.partialScan,
      );

      final restored = HistoryItem.fromJson(item.toJson());

      expect(restored.verdict, Verdict.partialScan);
      expect(restored.hasFinalScore, isFalse);
    },
  );

  test(
    'legacy low-score records are not silently treated as clean',
    () {
      final restored = HistoryItem.fromJson({
        'id': 3,
        'k': 1,
        't': 'رسالة (10 حرف)',
        's': 0,
        'ms': 3,
      });

      expect(restored.verdict, Verdict.partialScan);
      expect(restored.hasFinalScore, isFalse);
    },
  );

  test(
    'completed no-indicator verdict remains distinguishable from partial',
    () {
      final restored = HistoryItem.fromJson({
        'id': 4,
        'k': 0,
        't': 'example.net',
        's': 0,
        'v': 'noIndicators',
        'ms': 4,
      });

      expect(restored.verdict, Verdict.noIndicators);
      expect(restored.hasFinalScore, isTrue);
    },
  );
}
