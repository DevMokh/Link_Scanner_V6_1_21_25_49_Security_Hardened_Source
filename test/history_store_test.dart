import 'dart:convert';

import 'package:cobra_shield/core/models.dart';
import 'package:cobra_shield/services/history_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = HistoryStore.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await store.clear();
  });

  HistoryItem makeItem(int id) => HistoryItem(
    id: id,
    kind: ScanKind.url,
    title: 'host$id.example',
    score: 0,
    time: DateTime.utc(2026, 12, 1),
    scanVerdict: Verdict.noIndicators,
  );

  test('concurrent and repeated loads do not duplicate history', () async {
    await store.add(makeItem(1));

    await Future.wait([store.load(), store.load(), store.load()]);
    await store.load();

    expect(store.items, hasLength(1));
    expect(store.items.single.id, 1);
  });

  test('concurrent additions persist in the same order as memory', () async {
    await Future.wait([store.add(makeItem(1)), store.add(makeItem(2))]);

    final preferences = await SharedPreferences.getInstance();
    final decoded = jsonDecode(preferences.getString('cobra.history.v1')!);
    final persistedIds = (decoded as List<dynamic>)
        .map((entry) => (entry as Map<String, dynamic>)['id'] as int)
        .toList();

    expect(store.items.map((item) => item.id), [2, 1]);
    expect(persistedIds, [2, 1]);
  });
}
