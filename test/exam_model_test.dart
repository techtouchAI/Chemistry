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
      expect(mid.parts.length, 8);
      expect(finalExam.parts.map((p) => p.label), mid.parts.map((p) => p.label));
      expect(finalExam.parts.map((p) => p.marks), mid.parts.map((p) => p.marks));
      expect(finalExam.selectedChapters.length, chapters[grade]!.length);
      expect(finalExam.title, contains('نهاية السنة'));
    }
  });
  test('compact defaults are used for new papers and preserved when saved', () {
    final paper = bank.create(1, 'final');
    expect(paper.lineSpacing, 1.05);
    expect(paper.questionSpacing, 2);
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
  test('Word centers the note and supports zero extra line spacing', () async {
    final paper = bank.create(1, 'final');
    paper.lineSpacing = 1;
    paper.questionSpacing = 0;
    final xml = utf8.decode(ExamExports.docx(paper), allowMalformed: true);
    expect(xml, contains('<w:jc w:val="center"/>'));
    expect(xml, contains('w:before="0" w:after="0" w:line="240"'));
    expect(ascii.decode((await ExamExports.pdf(paper)).take(4).toList()), '%PDF');
  });
  test('automatic columns and saved overrides preserve item order', () {
    final paper = bank.create(1, 'final');
    expect(paper.parts.firstWhere((p) => p.type == 'def').layoutColumns, 3);
    expect(paper.parts.firstWhere((p) => p.type == 'symbol').layoutColumns, 3);
    final explain = paper.parts.firstWhere((p) => p.type == 'explain');
    expect(explain.layoutColumns, 2);
    explain.columns = 1;
    paper.columnSpacing = 7;
    final restored = ExamPaper.fromJson(paper.toJson());
    expect(restored.parts.firstWhere((p) => p.type == 'explain').layoutColumns, 1);
    expect(restored.columnSpacing, 7);
    final legacy = paper.toJson()..remove('columnSpacing');
    expect(ExamPaper.fromJson(legacy).columnSpacing, ExamPaper.defaultColumnSpacing);
  });
  test('Word arranges six definitions and symbols in two RTL rows', () {
    final paper = bank.create(2, 'final');
    final def = paper.parts.firstWhere((p) => p.type == 'def');
    final symbol = paper.parts.firstWhere((p) => p.type == 'symbol');
    def.items = bank.items.where((q) => q.grade == 2 && q.type == 'def').take(6).toList();
    symbol.items = bank.items.where((q) => q.grade == 2 && q.type == 'symbol').take(6).toList();
    paper.parts = [def, symbol];
    final xml = utf8.decode(ExamExports.docx(paper), allowMalformed: true);
    final tables = RegExp(r'<w:tbl>.*?</w:tbl>').allMatches(xml).map((m) => m.group(0)!).toList();
    expect(tables.length, 2);
    for (final table in tables) {
      expect(table, contains('<w:bidiVisual/>'));
      expect(RegExp(r'<w:tr>').allMatches(table).length, 2);
      expect(RegExp(r'<w:tc>').allMatches(table).length, 6);
    }
    for (var i = 0; i < 6; i++) {
      expect(tables[0], contains(def.items[i].text));
      expect(tables[1], contains(symbol.items[i].text));
      if (i > 0) expect(tables[0].indexOf(def.items[i].text), greaterThan(tables[0].indexOf(def.items[i - 1].text)));
    }
  });
  test('PDF supports multi-column questions and answer sheets', () async {
    final paper = bank.create(2, 'final');
    bank.generate(paper, random: Random(3));
    expect(ascii.decode((await ExamExports.pdf(paper)).take(4).toList()), '%PDF');
    expect(ascii.decode((await ExamExports.pdf(paper, answers: true)).take(4).toList()), '%PDF');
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
    p.parts[0].items = [p.parts[0].items.first.edit(text: 'وازن المعادلة: 2H₂ + O₂ → 2H₂O')];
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


  test('PDF keeps the questions sheet on a single A4 page', () async {
    final paper = bank.create(1, 'final');
    bank.generate(paper, random: Random(4));
    final bytes = await ExamExports.pdf(paper);
    final content = ascii.decode(bytes, allowInvalid: true);
    // PDF name tokens are self-delimiting: package:pdf writes /Type/Page
    // with no space, and a word boundary still excludes the /Pages tree object.
    final pages = RegExp(r'/Type\s*/Page\b').allMatches(content).length;
    expect(pages, 1, reason: 'the questions sheet must stay on one sheet');
  });

  test('PDF lets the answers edition flow onto extra sheets without forcing', () async {
    final paper = bank.create(1, 'final');
    bank.generate(paper, random: Random(4));
    final bytes = await ExamExports.pdf(paper, answers: true);
    final content = ascii.decode(bytes, allowInvalid: true);
    final pages = RegExp(r'/Type\s*/Page\b').allMatches(content).length;
    expect(pages, greaterThanOrEqualTo(2),
      reason: 'answers are never compressed onto one sheet — they flow naturally');
  });

  test('Word shrinks the font when the paper would overflow one page', () {
    final paper = bank.create(1, 'final');
    paper.parts[0].count = 20;
    paper.parts[0].items = List.generate(20, (i) => BankItem(
      id: 'overflow-$i', grade: 1, type: paper.parts[0].type, chapter: 1, page: 1,
      text: 'سؤال طويل جدا يتجاوز مساحة الورقة الواحدة ويكرر الوصف مرارا حتى يضطر المخرج لتصغير الخط $i',
      answer: 'إجابة مطولة تحتاج إلى أكثر من سطر عند الطباعة في ورقة وورد $i',
      source: 'اختبار', sourceKind: 'custom'));
    final xml = utf8.decode(ExamExports.docx(paper), allowMalformed: true);
    final size = int.parse(RegExp(r'<w:sz w:val="(\d+)"').firstMatch(xml)!.group(1)!);
    expect(size, lessThan((paper.fontSize * 2).round()));
    expect(size, greaterThanOrEqualTo(14)); // never below 7pt
    // Spacing attributes stay untouched so line/question settings remain exact.
    expect(xml, contains('w:line="${(paper.lineSpacing.clamp(1, 2) * 240).round()}"'));
    // The answers edition is never forced onto one page («دون اجبار»): the
    // configured font is kept and the content flows onto extra sheets.
    final xmlAnswers = utf8.decode(ExamExports.docx(paper, answers: true), allowMalformed: true);
    final sizeAnswers = int.parse(RegExp(r'<w:sz w:val="(\d+)"').firstMatch(xmlAnswers)!.group(1)!);
    expect(sizeAnswers, (paper.fontSize * 2).round());
  });

  test('official templates close after five questions, not after paired parts', () {
    for (final grade in [1, 2]) {
      final paper = bank.create(grade, 'mid');
      final flags = questionEndFlags(paper.parts);
      expect(flags.length, paper.parts.length);
      expect(flags.where((f) => f).length, 5);
      expect(flags.last, isTrue);
      // س٢ / أ must not close the second question; its ب) part does.
      expect(flags[1], isFalse);
      expect(flags[2], isTrue);
    }
    expect(partQuestionNumber('س٢ / أ) ارسم ذرة'), 2);
    expect(partQuestionNumber('س10 / سؤال'), 10);
    expect(partQuestionNumber('ب) أجب عما يأتي:'), isNull);
  });

  test('teacher names round-trip and appear on opposite sides of the Word sheet', () {
    final paper = bank.create(1, 'mid');
    paper.teacherRight = 'أ. محمد العلي';
    paper.teacherLeft = 'أ. سارة حسن';
    final restored = ExamPaper.fromJson(paper.toJson());
    expect(restored.teacherRight, 'أ. محمد العلي');
    expect(restored.teacherLeft, 'أ. سارة حسن');
    final legacy = paper.toJson()..remove('teacherRight')..remove('teacherLeft');
    expect(ExamPaper.fromJson(legacy).teacherRight, '');
    expect(ExamPaper.fromJson(legacy).teacherLeft, '');
    final xml = utf8.decode(ExamExports.docx(paper), allowMalformed: true);
    expect(xml, contains('أ. محمد العلي'));
    expect(xml, contains('أ. سارة حسن'));
  });

  test('custom part counts and the widest line gap survive saving', () {
    final paper = bank.create(2, 'mid');
    paper.parts = [ExamPart(type: 'list', label: 'س١ / اذكر ما يأتي:', count: 3, marks: 10, items: [])];
    paper.lineSpacing = 2.5; // 1 + 15/10: widest extra gap at the smallest font
    final restored = ExamPaper.fromJson(paper.toJson());
    expect(restored.parts.length, 1);
    expect(restored.parts.single.type, 'list');
    expect(restored.lineSpacing, 2.5);
  });

}
