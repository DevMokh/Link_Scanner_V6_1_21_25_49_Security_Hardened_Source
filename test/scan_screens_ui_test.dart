import 'package:cobra_shield/core/models.dart';
import 'package:cobra_shield/core/theme.dart';
import 'package:cobra_shield/screens/history_screen.dart';
import 'package:cobra_shield/screens/message_scan_screen.dart';
import 'package:cobra_shield/services/history_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child) {
  return MaterialApp(
    theme: buildTheme(),
    locale: const Locale('ar'),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: child),
    ),
  );
}

HistoryItem _item(int id, String title, Verdict verdict) {
  return HistoryItem(
    id: id,
    kind: ScanKind.url,
    title: title,
    score: verdict == Verdict.noIndicators ? 0 : 70,
    time: DateTime.utc(2026, 12, 1),
    scanVerdict: verdict,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await HistoryStore.instance.clear();
  });

  testWidgets('message scan clearly states that message text stays local', (
    tester,
  ) async {
    await tester.view.setPhysicalSize(const Size(900, 1800));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app(const MessageScanScreen()));

    expect(
      find.text(
        'التحليل محلي على الجهاز. نص الرسالة لا يُرسل للخادم ولا يُحفظ في السجل.',
      ),
      findsOneWidget,
    );
    expect(find.text('أمثلة توضيحية للاختبار فقط — استخدمها دون فتح أي رابط.'), findsOneWidget);
    expect(find.text('افحص من صورة أو لقطة شاشة'), findsOneWidget);
  });

  testWidgets('needs-review filter contains partial and failed scans only', (
    tester,
  ) async {
    await tester.view.setPhysicalSize(const Size(900, 1800));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await HistoryStore.instance.add(
      _item(1, 'partial.example', Verdict.partialScan),
    );
    await HistoryStore.instance.add(
      _item(2, 'failed.example', Verdict.analysisFailed),
    );
    await HistoryStore.instance.add(
      _item(3, 'clear.example', Verdict.noIndicators),
    );

    await tester.pumpWidget(
      _app(HistoryScreen(onTab: (_) {})),
    );
    await tester.pumpAndSettle();

    final filter = find.text('يحتاج مراجعة');
    await tester.ensureVisible(filter);
    await tester.tap(filter);
    await tester.pumpAndSettle();

    expect(find.text('partial.example'), findsOneWidget);
    expect(find.text('failed.example'), findsOneWidget);
    expect(find.text('clear.example'), findsNothing);
  });

  testWidgets('empty history offers working URL and message navigation', (
    tester,
  ) async {
    await tester.view.setPhysicalSize(const Size(900, 1800));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tabs = <int>[];
    await tester.pumpWidget(
      _app(HistoryScreen(onTab: tabs.add)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('فحص رابط'));
    expect(tabs, <int>[1]);
    await tester.tap(find.text('تحليل رسالة'));
    expect(tabs, <int>[1, 2]);
  });
}
