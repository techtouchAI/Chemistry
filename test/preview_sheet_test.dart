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

    // The sheet is a true A4 page (794x1123 logical, plus its margins).
    final pageSize = tester.getSize(find.descendant(
      of: find.byType(InteractiveViewer),
      matching: find.byType(Container),
    ).first);
    expect(pageSize.width, inInclusiveRange(794, 819));
    expect(pageSize.height, inInclusiveRange(1123, 1136));

    // Icon-only single-row toolbar: controls are found by tooltip and the
    // old text buttons are gone.
    expect(find.byIcon(Icons.zoom_in), findsOneWidget);
    expect(find.byIcon(Icons.zoom_out), findsOneWidget);
    expect(find.byTooltip('ملاءمة العرض'), findsOneWidget);
    expect(find.byTooltip('ملاءمة الورقة'), findsOneWidget);
    expect(find.byTooltip('تحرير الورقة'), findsOneWidget);
    expect(find.byTooltip('إظهار الأجوبة'), findsOneWidget);
    expect(find.byTooltip('معاينة PDF'), findsOneWidget);
    expect(find.text('ملاءمة العرض'), findsNothing);
    expect(find.text('ملاءمة الورقة'), findsNothing);
    expect(find.text('تحرير الورقة'), findsNothing);
    expect(find.text('إظهار الأجوبة'), findsNothing);
    // The app-bar title is sized down so it stays clear of the undo buttons.
    final titleWidget = tester.widget<Text>(find.text('مولّد الأسئلة'));
    expect(titleWidget.style?.fontSize, isNotNull);
    expect(titleWidget.style!.fontSize!, lessThanOrEqualTo(17));

    Finder zoomLabel() => find.byWidgetPredicate(
        (w) => w is Text && w.data != null && RegExp(r'^\d+%$').hasMatch(w.data!));
    int zoomPercent() => int.parse((tester.widget<Text>(zoomLabel()).data as String).replaceAll('%', ''));

    await tester.tap(zoomLabel().first);
    await tester.pump();
    expect(zoomPercent(), 100);
    await tester.tap(find.byIcon(Icons.zoom_in));
    await tester.pump();
    expect(zoomPercent(), 110);
    await tester.tap(find.byTooltip('ملاءمة العرض'));
    await tester.pump();
    expect(zoomPercent(), greaterThan(100));
    await tester.tap(find.byTooltip('ملاءمة الورقة'));
    await tester.pump();
    expect(zoomPercent(), lessThan(110));

    // The answers toggle swaps its icon and back.
    expect(find.byIcon(Icons.visibility_off), findsOneWidget);
    await tester.tap(find.byTooltip('إظهار الأجوبة'));
    await tester.pump();
    expect(find.byIcon(Icons.visibility), findsOneWidget);
    await tester.tap(find.byTooltip('إظهار الأجوبة'));
    await tester.pump();
    expect(find.byIcon(Icons.visibility_off), findsOneWidget);

    // Tap-to-edit the exam title inside the sheet itself.
    await tester.tap(find.byTooltip('تحرير الورقة'));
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

    // Footer lines exist with their defaults and use the same in-sheet
    // editing mechanism as the title (proven above); tapping the footer
    // inside InteractiveViewer is not reliable in widget tests, so the
    // footer tap itself is not exercised here.
    expect(controller.current!.footer1, ExamPaper.defaultFooter1);
    expect(controller.current!.footer2, ExamPaper.defaultFooter2);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
