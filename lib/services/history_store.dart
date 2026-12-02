import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/models.dart';

/// سجل الفحوصات المحلي. لا يحفظ نص الرسائل نهائيًا (حماية للخصوصية)،
/// فقط العنوان المختصر والدرجة والحكم النهائي والوقت.
class HistoryStore extends ChangeNotifier {
  HistoryStore._();

  static final HistoryStore instance = HistoryStore._();
  static const String _key = 'cobra.history.v1';
  static const int maxItems = 100;

  final List<HistoryItem> _items = <HistoryItem>[];
  List<HistoryItem> get items => List<HistoryItem>.unmodifiable(_items);

  /// Replaces only the in-memory snapshot for widget tests; never touches
  /// SharedPreferences or the production persistence queue.
  @visibleForTesting
  void replaceItemsForTest(Iterable<HistoryItem> items) {
    _mutationVersion++;
    _items
      ..clear()
      ..addAll(items.take(maxItems));
    _saveQueue = Future<void>.value();
    notifyListeners();
  }

  Future<void>? _loadInFlight;
  Future<void> _saveQueue = Future<void>.value();
  int _mutationVersion = 0;

  /// Repeated and concurrent callers share one load. Loading replaces the
  /// snapshot instead of appending, so advanced scans cannot duplicate history.
  Future<void> load() {
    final active = _loadInFlight;
    if (active != null) return active;

    final operation = _loadFromStorage();
    late final Future<void> shared;
    shared = operation.whenComplete(() {
      if (identical(_loadInFlight, shared)) _loadInFlight = null;
    });
    _loadInFlight = shared;
    return shared;
  }

  Future<void> _loadFromStorage() async {
    try {
      // Do not race a read against writes already requested by this process.
      final versionBeforeWait = _mutationVersion;
      await _saveQueue;
      if (versionBeforeWait != _mutationVersion) return;
      final versionAtReadStart = _mutationVersion;
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_key);
      final loaded = <HistoryItem>[];

      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is! List) return;
        for (final entry in decoded) {
          if (entry is! Map) continue;
          try {
            loaded.add(HistoryItem.fromJson(Map<String, dynamic>.from(entry)));
          } catch (_) {
            // Skip one malformed record without discarding valid history.
          }
          if (loaded.length >= maxItems) break;
        }
      }

      // If a user action changed history while preferences were loading,
      // keep the newer in-memory state instead of overwriting it with a stale read.
      if (versionAtReadStart != _mutationVersion) return;
      _items
        ..clear()
        ..addAll(loaded);
      notifyListeners();
    } catch (_) {
      // Corrupt/unavailable storage must not crash scanning or erase memory.
    }
  }

  /// Serializes snapshots so a slower earlier write cannot overwrite a newer one.
  Future<void> _save() {
    final snapshot = jsonEncode(_items.map((item) => item.toJson()).toList());
    final next = _saveQueue.then((_) async {
      try {
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString(_key, snapshot);
      } catch (_) {
        // Local scanning remains available if persistence is unavailable.
      }
    });
    _saveQueue = next;
    return next;
  }

  Future<void> add(HistoryItem item) async {
    _mutationVersion++;
    _items.insert(0, item);
    if (_items.length > maxItems) {
      _items.removeRange(maxItems, _items.length);
    }
    final save = _save();
    notifyListeners();
    await save;
  }

  Future<void> remove(int id) async {
    _mutationVersion++;
    _items.removeWhere((item) => item.id == id);
    final save = _save();
    notifyListeners();
    await save;
  }

  Future<void> clear() async {
    _mutationVersion++;
    _items.clear();
    final save = _save();
    notifyListeners();
    await save;
  }
}
