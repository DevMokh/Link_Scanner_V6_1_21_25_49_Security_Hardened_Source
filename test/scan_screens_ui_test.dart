import 'package:cobra_shield/core/models.dart';
import 'package:cobra_shield/core/theme.dart';
import 'package:cobra_shield/screens/history_screen.dart';
import 'package:cobra_shield/screens/message_scan_screen.dart';
import 'package:cobra_shield/services/history_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) {
  // Keep tickers enabled: WidgetTester.tap may need a scroll animation
  // to bring off-screen controls into view before dispatching a tap.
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
    print('HISTORY_DIAG setup: before mock prefs');
    SharedPreferences.setMockInitialValues(<String, Object>{});
    print('HISTORY_DIAG setup: before history clear');
    await HistoryStore.instance.clear();
    print('HISTORY_DIAG setup: after history clear');
  });

  testWidgets('message scan clearly states that message text stays local', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app(const MessageScanScreen()));
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text(
        'التحليل محلي على الجهاز. نص الرسالة لا يُرسل للخادم ولا يُحفظ في السجل.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('أمثلة توضيحية للاختبار فقط — استخدمها دون فتح أي رابط.'),
      findsOneWidget,
    );
    expect(find.text('افحص من صورة أو لقطة شاشة'), findsOneWidget);
  });

  testWidgets('needs-review filter contains partial and failed scans only', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    print('HISTORY_DIAG needs-review: before add partial');
    await HistoryStore.instance.add(
      _item(1, 'partial.example', Verdict.partialScan),
    );
    print('HISTORY_DIAG needs-review: after add partial');
    print('HISTORY_DIAG needs-review: before add failed');
    await HistoryStore.instance.add(
      _item(2, 'failed.example', Verdict.analysisFailed),
    );
    print('HISTORY_DIAG needs-review: after add failed');
    print('HISTORY_DIAG needs-review: before add clear');
    await HistoryStore.instance.add(
      _item(3, 'clear.example', Verdict.noIndicators),
    );
    print('HISTORY_DIAG needs-review: after add clear');

    print('HISTORY_DIAG needs-review: before pumpWidget');
    await tester.pumpWidget(_app(HistoryScreen(onTab: (_) {})));
    print('HISTORY_DIAG needs-review: after pumpWidget');
    await tester.pump(const Duration(milliseconds: 300));
    print('HISTORY_DIAG needs-review: after pump 300');

    final filter = find.text('يحتاج مراجعة');
    expect(filter, findsOneWidget);
    // Invoke the chip callback directly. tester.tap() calls ensureVisible(),
    // which can start nested horizontal/vertical scroll animations in this
    // screen and leave the widget test waiting for the 10-minute timeout.
    final filterChip = tester.widget<ChoiceChip>(
      find.ancestor(of: filter, matching: find.byType(ChoiceChip)),
    );
    filterChip.onSelected!(true);
    await tester.pump();

    expect(find.text('partial.example'), findsOneWidget);
    expect(find.text('failed.example'), findsOneWidget);
    expect(find.text('clear.example'), findsNothing);
  }, timeout: const Timeout(Duration(seconds: 30)));

  testWidgets('empty history offers working URL and message navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tabs = <int>[];
    print('HISTORY_DIAG empty: before pumpWidget');
    await tester.pumpWidget(_app(HistoryScreen(onTab: tabs.add)));
    print('HISTORY_DIAG empty: after pumpWidget');
    await tester.pump(const Duration(milliseconds: 300));
    print('HISTORY_DIAG empty: after pump 300');

    // Exercise the real button callbacks without triggering implicit
    // ensureVisible scroll animations in the widget-test environment.
    final urlButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'فحص رابط'),
    );
    urlButton.onPressed!();
    await tester.pump();
    expect(tabs, <int>[1]);

    final messageButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'تحليل رسالة'),
    );
    messageButton.onPressed!();
    await tester.pump();
    expect(tabs, <int>[1, 2]);
  }, timeout: const Timeout(Duration(seconds: 30)));
}
