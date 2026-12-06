import 'package:cobra_shield/core/models.dart';
import 'package:cobra_shield/core/theme.dart';
import 'package:cobra_shield/screens/history_screen.dart';
import 'package:cobra_shield/screens/image_scan_screen.dart';
import 'package:cobra_shield/screens/message_scan_screen.dart';
import 'package:cobra_shield/screens/url_scan_screen.dart';
import 'package:cobra_shield/services/history_store.dart';
import 'package:cobra_shield/widgets/scan_report.dart';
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

  setUp(() {
    HistoryStore.instance.replaceItemsForTest(const <HistoryItem>[]);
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

  testWidgets('editing a scanned URL clears its previous report', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app(const UrlScanScreen()));
    await tester.pump(const Duration(milliseconds: 300));

    final input = find.byType(TextField).first;
    await tester.enterText(input, 'https://example.com/login');
    await tester.tap(find.text('ابدأ تحليل الرابط'));
    await tester.pumpAndSettle();

    expect(find.text('النتيجة الأساسية (على جهازك)'), findsOneWidget);

    await tester.enterText(input, 'https://another.example.net/login');
    await tester.pumpAndSettle();

    expect(find.text('النتيجة الأساسية (على جهازك)'), findsNothing);
  }, timeout: const Timeout(Duration(seconds: 30)));

  testWidgets('editing image-scan text clears the previous report', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app(const ImageScanScreen()));
    await tester.pump(const Duration(milliseconds: 300));

    final input = find.byType(TextField).first;
    await tester.enterText(
      input,
      'تم إيقاف حسابك مؤقتًا، راجع https://example.com/login لتأكيد البيانات',
    );
    await tester.tap(find.text('حلّل النص المستخرج'));
    await tester.pumpAndSettle();

    expect(find.byType(ScanSummaryCard), findsOneWidget);

    await tester.enterText(input, 'تم تعديل النص بعد الفحص');
    await tester.pumpAndSettle();

    expect(find.byType(ScanSummaryCard), findsNothing);
  }, timeout: const Timeout(Duration(seconds: 30)));

  testWidgets('needs-review filter contains partial and failed scans only', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    HistoryStore.instance.replaceItemsForTest(<HistoryItem>[
      _item(1, 'partial.example', Verdict.partialScan),
      _item(2, 'failed.example', Verdict.analysisFailed),
      _item(3, 'clear.example', Verdict.noIndicators),
    ]);

    await tester.pumpWidget(_app(HistoryScreen(onTab: (_) {})));
    await tester.pump(const Duration(milliseconds: 300));

    final filter = find.text('يحتاج مراجعة');
    expect(filter, findsOneWidget);
    await tester.tap(filter);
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
    await tester.pumpWidget(_app(HistoryScreen(onTab: tabs.add)));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('فحص رابط'));
    await tester.pump();
    expect(tabs, <int>[1]);

    await tester.tap(find.text('تحليل رسالة'));
    await tester.pump();
    expect(tabs, <int>[1, 2]);
  }, timeout: const Timeout(Duration(seconds: 30)));
}
