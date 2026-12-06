import 'package:cobra_shield/core/theme.dart';
import 'package:cobra_shield/widgets/tools_extra.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('sender tool clears output when sender input changes', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: const Scaffold(
          body: SingleChildScrollView(child: SenderTool()),
        ),
      ),
    );

    final senderField = find.byType(TextField).first;
    await tester.enterText(senderField, '01012345678');
    await tester.tap(find.text('افحص المرسل'));
    await tester.pump();

    expect(find.textContaining('/100'), findsOneWidget);

    await tester.enterText(senderField, 'BankName');
    await tester.pump();

    expect(find.textContaining('/100'), findsNothing);
  });
}
