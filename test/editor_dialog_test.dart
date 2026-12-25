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

  testWidgets('editing and saving header with a focused field closes safely', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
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
    final header = find.text('٢. الترويسة والخط والتباعد');
    await tester.scrollUntilVisible(header, 350, scrollable: find.descendant(
      of: find.byType(ListView).first, matching: find.byType(Scrollable)).first);
    await tester.tap(header);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    // Font/spacing tools moved to the preview tab: the dialog has no sliders.
    expect(find.byType(Slider), findsNothing);
    final note = find.widgetWithText(TextField, 'الملاحظة');
    await tester.ensureVisible(note);
    await tester.tap(note);
    await tester.enterText(note, 'ملاحظة للاختبار');
    await tester.tap(find.text('حفظ').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    expect(controller.current!.note, 'ملاحظة للاختبار');
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('editor dialog keeps text controller alive until route is removed', (tester) async {
    final controller = TextEditingController();
    var finished = false;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(
      body: TextButton(onPressed: () async {
        await showEditorDialog<void>(context, (dialogContext) => AlertDialog(
          content: TextField(controller: controller, autofocus: true),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
        ));
        controller.dispose();
        finished = true;
      }, child: const Text('Open')),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    await tester.enterText(find.byType(TextField), 'test');
    await tester.tap(find.text('Close'));
    await tester.pump();
    expect(finished, isFalse);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    expect(finished, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing the wording of a part that contains items asks first', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final controller = ExamController(
      bank,
      await SharedPreferences.getInstance(),
    )..create(2, 'final');
    final part = controller.current!.parts.first;
    part.items.add(BankItem(id: 'confirm-1', grade: 2, type: part.type, chapter: 1,
      page: 1, text: 'بند تجريبي', answer: 'إجابة', source: 'اختبار', sourceKind: 'custom'));
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: ComposerScreen(controller: controller),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    // A plain finder on purpose: the list builds its children lazily, and
    // dragUntilVisible polls finder.evaluate() before the tile exists — a
    // `.first` finder throws StateError on empty candidates there.
    final tile = find.text(part.label);
    await tester.scrollUntilVisible(tile, 350, scrollable: find.descendant(
      of: find.byType(ListView).first, matching: find.byType(Scrollable)).first);
    await tester.tap(tile);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    final editButton = find.text('تعديل عنوان الفقرة ودرجاتها');
    await tester.ensureVisible(editButton);
    await tester.tap(editButton);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    final field = find.widgetWithText(TextField, 'التعليمات');
    await tester.enterText(field, 'منطوق جديد للاختبار');
    await tester.tap(find.text('حفظ').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    // The confirmation appears because the part contains an item.
    expect(find.text('تأكيد تعديل المنطوق'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    expect(controller.current!.parts.first.label, part.label);
    expect(tester.takeException(), isNull);
    // Try again and confirm: the wording change is applied.
    await tester.tap(find.text('تعديل عنوان الفقرة ودرجاتها'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    await tester.enterText(find.widgetWithText(TextField, 'التعليمات'), 'منطوق جديد للاختبار');
    await tester.tap(find.text('حفظ').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    await tester.tap(find.text('متابعة التعديل'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    expect(controller.current!.parts.first.label, 'منطوق جديد للاختبار');
    // Changing only the marks asks nothing and saves directly.
    await tester.tap(find.text('تعديل عنوان الفقرة ودرجاتها'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    await tester.enterText(find.widgetWithText(TextField, 'الدرجات'), '25');
    await tester.tap(find.text('حفظ').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    expect(find.text('تأكيد تعديل المنطوق'), findsNothing);
    expect(controller.current!.parts.first.marks, 25);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('header saves both teacher names; parts can be added and retyped', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final controller = ExamController(
      bank,
      await SharedPreferences.getInstance(),
    )..create(1, 'mid');
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: ComposerScreen(controller: controller),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    final scrollable = find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first;
    final header = find.text('٢. الترويسة والخط والتباعد');
    await tester.scrollUntilVisible(header, 350, scrollable: scrollable);
    await tester.tap(header);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    final rightField = find.byKey(const ValueKey('teacher-right-field'));
    final leftField = find.byKey(const ValueKey('teacher-left-field'));
    expect(rightField, findsOneWidget);
    expect(leftField, findsOneWidget);
    await tester.ensureVisible(rightField);
    await tester.enterText(rightField, 'أ. محمد العلي');
    await tester.ensureVisible(leftField);
    await tester.enterText(leftField, 'أ. سارة حسن');
    await tester.tap(find.text('حفظ').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    expect(controller.current!.teacherRight, 'أ. محمد العلي');
    expect(controller.current!.teacherLeft, 'أ. سارة حسن');
    // A new part can be appended from the editor list.
    final addButton = find.byKey(const ValueKey('add-part-button'));
    await tester.scrollUntilVisible(addButton, 350, scrollable: scrollable);
    expect(addButton, findsOneWidget);
    // The part dialog now offers a type selector with every bank type.
    final tile = find.text(controller.current!.parts.first.label);
    await tester.scrollUntilVisible(tile, -350, scrollable: scrollable);
    await tester.tap(tile);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    final editButton = find.text('تعديل عنوان الفقرة ودرجاتها');
    await tester.ensureVisible(editButton);
    await tester.tap(editButton);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('part-type-dropdown')), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
