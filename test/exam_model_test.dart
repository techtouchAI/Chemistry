import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chemistry_intermediate/exam_model.dart';
import 'package:chemistry_intermediate/exam_exports.dart';
import 'package:chemistry_intermediate/exam_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExamBank bank;
  setUpAll(() async {
    bank = ExamBank.fromJson(jsonDecode(await rootBundle.loadString('assets/content/chemistry_bank.json')) as Map<String, dynamic>);
  });
  test('same image template for midyear and final in each grade', () {
    for (final grade in [1, 2]) {
      final mid = bank.create(grade, 'mid'), finalExam = bank.create(grade, 'final');
      expect(mid.parts.length, 12);
      expect(finalExam.parts.map((p) => p.label), mid.parts.map((p) => p.label));
      expect(finalExam.parts.map((p) => p.marks), mid.parts.map((p) => p.marks));
      expect(finalExam.selectedChapters.length, chapters[grade]!.length);
      expect(finalExam.title, contains('نهاية السنة'));
    }
  });
  test('compact defaults are used for new papers and preserved when saved', () {
    final paper = bank.create(1, 'final');
    expect(paper.lineSpacing, 1.2);
    expect(paper.questionSpacing, 4);
    paper.lineSpacing = 1.7;
    paper.questionSpacing = 12;
    final restored = ExamPaper.fromJson(paper.toJson());
    expect(restored.lineSpacing, 1.7);
    expect(restored.questionSpacing, 12);
  });
  test('Word export applies line and question spacing settings', () {
    final paper = bank.create(1, 'final');
    paper.lineSpacing = 1.2;
    paper.questionSpacing = 4;
    final xml = utf8.decode(ExamExports.docx(paper), allowMalformed: true);
    expect(xml, contains('w:before="0" w:after="0" w:line="288" w:lineRule="auto"'));
    expect(xml, contains('w:before="0" w:after="80" w:line="288" w:lineRule="auto"'));
    paper.lineSpacing = 1.5;
    paper.questionSpacing = 10;
    final custom = utf8.decode(ExamExports.docx(paper), allowMalformed: true);
    expect(custom, contains('w:before="0" w:after="200" w:line="360" w:lineRule="auto"'));
  });
  test('generator respects grade, source and chapter scope without repeated IDs', () {
    for (final grade in [1, 2]) {
      final p = bank.create(grade, 'mid'); p.sourceScope = 'handout';
      bank.generate(p, random: Random(2));
      final items = p.parts.expand((part) => part.items).toList();
      expect(items, isNotEmpty);
      expect(items.every((q) => q.grade == grade && q.sourceKind == 'handout' && p.selectedChapters.contains(q.chapter)), isTrue);
      expect(items.map((q) => q.id).toSet().length, items.length);
    }
  });
  test('empty scope leaves explicit shortages rather than unrelated content', () {
    final p = bank.create(1, 'mid'); p.selectedChapters.clear(); bank.generate(p);
    expect(p.parts.every((part) => part.items.isEmpty && part.count > 0), isTrue);
  });
  test('Word and PDF exporters create document signatures', () async {
    final p = bank.create(1, 'final'); bank.generate(p, random: Random(1));
    final word = ExamExports.docx(p), pdf = await ExamExports.pdf(p);
    expect(word.take(4).toList(), [0x50, 0x4b, 0x03, 0x04]);
    expect(utf8.decode(word, allowMalformed: true), contains('<w:rtl w:val="0"/>'));
    expect(ascii.decode(pdf.take(4).toList()), '%PDF');
  });
  test('undo, backup merge and invalid backup handling', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = ExamController(bank, await SharedPreferences.getInstance());
    controller.create(1, 'final');
    controller.edit((paper) => paper.title = 'عنوان مخصص');
    expect(controller.current!.title, 'عنوان مخصص');
    controller.undo();
    expect(controller.current!.title, 'أسئلة امتحان نهاية السنة');
    controller.redo();
    expect(controller.current!.title, 'عنوان مخصص');
    final backup = controller.backup();
    final imported = ExamController(bank, await SharedPreferences.getInstance());
    final result = imported.restore(backup, replace: false);
    expect(result.added, 1);
    expect(imported.papers.single.title, 'عنوان مخصص');
    expect(() => imported.restore('{"version": 99}', replace: true), throwsFormatException);
    expect(imported.papers.length, 1);
    controller.dispose(); imported.dispose();
  });

}
