import 'dart:convert';

import 'package:chemistry_intermediate/exam_controller.dart';
import 'package:chemistry_intermediate/exam_model.dart';
import 'package:chemistry_intermediate/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ExamBank bank;
  setUpAll(() async {
    final raw = await rootBundle.loadString('assets/content/chemistry_bank.json');
    bank = ExamBank.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  });

  testWidgets('preview sheet: zoom controls, fit, and tap-to-edit inside the sheet', (tester) async {
    tester.view.physicalSize = const Size(900, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final controller = ExamController(
      bank,
      await SharedPreferences.getInstance(),
    )..create(2, 'final');
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: ComposerScreen(controller: controller),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));

    await tester.tap(find.text('معاينة'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));

    // Zoom controls are present in the preview tab.
    expect(find.byIcon(Icons.zoom_in), findsOneWidget);
    expect(find.byIcon(Icons.zoom_out), findsOneWidget);
    expect(find.text('ملاءمة العرض'), findsOneWidget);
    expect(find.text('ملاءمة الورقة'), findsOneWidget);
    expect(find.text('تحرير الورقة'), findsOneWidget);

    Finder zoomLabel() => find.byWidgetPredicate(
        (w) => w is Text && w.data != null && RegExp(r'^\d+%$').hasMatch(w.data!));
    int zoomPercent() => int.parse((tester.widget<Text>(zoomLabel()).data as String).replaceAll('%', ''));

    await tester.tap(zoomLabel().first);
    await tester.pump();
    expect(zoomPercent(), 100);
    await tester.tap(find.byIcon(Icons.zoom_in));
    await tester.pump();
    expect(zoomPercent(), 110);
    await tester.tap(find.text('ملاءمة الورقة'));
    await tester.pump();
    expect(zoomPercent(), lessThan(110));

    // Tap-to-edit the exam title inside the sheet itself.
    await tester.tap(find.text('تحرير الورقة'));
    await tester.pump();
    final titleText = find.descendant(
      of: find.byType(InteractiveViewer),
      matching: find.text('أسئلة امتحان نهاية السنة'),
    );
    await tester.ensureVisible(titleText.first);
    await tester.tap(titleText.first);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    final field = find.byKey(const ValueKey('sheet-edit-field-title'));
    expect(field, findsOneWidget);
    await tester.enterText(field, 'عنوان معدّل من الورقة');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    expect(controller.current!.title, 'عنوان معدّل من الورقة');

    // The footer line is editable in the sheet too. Zoom far out first so the
    // footer (below the fold at fit-page zoom) is within the viewport.
    expect(controller.current!.footer1, ExamPaper.defaultFooter1);
    await tester.tap(zoomLabel().first);
    await tester.pump();
    for (var k = 0; k < 8; k++) {
      await tester.tap(find.byIcon(Icons.zoom_out));
      await tester.pump(const Duration(milliseconds: 50));
    }
    final footerText = find.descendant(
      of: find.byType(InteractiveViewer),
      matching: find.text(ExamPaper.defaultFooter1),
    );
    await tester.ensureVisible(footerText.first);
    await tester.tap(footerText.first);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    final footerField = find.byKey(const ValueKey('sheet-edit-field-footer1'));
    expect(footerField, findsOneWidget);
    await tester.enterText(footerField, 'بالتوفيق للجميع');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    expect(controller.current!.footer1, 'بالتوفيق للجميع');

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
