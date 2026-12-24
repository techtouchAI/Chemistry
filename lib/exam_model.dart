import 'dart:convert';
import 'dart:math';

const gradeNames = <int, String>{1: 'الأول المتوسط', 2: 'الثاني المتوسط'};

/// Arabic names of every question type known to the bank.
const Map<String, String> partTypeNames = {
  'def': 'تعريف',
  'fill': 'فراغات',
  'symbol': 'رمز وعدد تأكسد',
  'formula': 'صيغة كيميائية',
  'formulaCheck': 'صحة الصيغة',
  'balance': 'موازنة معادلة',
  'atoms': 'عدد الذرات',
  'atomic': 'عدد ذري وكتلي',
  'draw': 'رسم ذرة وأيون',
  'bond': 'نوع الترابط',
  'compare': 'مقارنة',
  'explain': 'شرح وتعليل',
  'list': 'سرد (اذكر/عدّد)',
  'choice': 'اختيار من متعدد',
  'tf': 'صواب وخطأ',
  'oxidation': 'عدد التأكسد',
  'ionic': 'مركبات أيونية',
};

/// Default official-style stem proposed when a part of this type is added.
const Map<String, String> partTypeStems = {
  'def': 'عرّف خمساً مما يأتي:',
  'fill': 'املأ الفراغات الآتية ولخمس فقط:',
  'symbol': 'اكتب رمز العنصر والعدد التأكسدي لخمس فقط:',
  'formula': 'اكتب الصيغة الكيميائية لثلاث فقط:',
  'formulaCheck': 'هل الصيغة الكيميائية صحيحة أم خاطئة مع التصحيح لاثنين فقط:',
  'balance': 'أكمل المعادلة الكيميائية ثم وازن لثلاث فقط:',
  'atoms': 'احسب عدد ذرات كل عنصر لاثنين فقط:',
  'atomic': 'ذرة العدد الكتلي لها معلوم وعددها الذري معلوم، ما عدد الإلكترونات والبروتونات والنيوترونات فيها؟:',
  'draw': 'ارسم ذرة وأيون أحد العناصر الآتية:',
  'bond': 'ما نوع الترابط بين ذرتي:',
  'compare': 'ما الفرق بين:',
  'explain': 'أجب عما يأتي:',
  'list': 'اذكر ما يأتي:',
  'choice': 'اختر الإجابة الصحيحة بين القوسين:',
  'tf': 'ضع كلمة (صح) أو (خطأ) أمام العبارات الآتية مع تصحيح الخطأ:',
  'oxidation': 'اكتب العدد التأكسدي لكل عنصر مما يأتي:',
  'ionic': 'ما المركبات الأيونية وما خواصها؟:',
};

/// Question number written at the start of a part label (س١، س٢...) or null.
int? partQuestionNumber(String label) {
  final m = RegExp(r'^\s*س\s*([0-9\u0660-\u0669\u06f0-\u06f9]+)').firstMatch(label);
  if (m == null) return null;
  var value = 0;
  for (final ch in m.group(1)!.split('')) {
    final c = ch.codeUnitAt(0);
    final d = c >= 0x660 && c <= 0x669
        ? c - 0x660
        : c >= 0x6f0 && c <= 0x6f9
            ? c - 0x6f0
            : c - 0x30;
    value = value * 10 + d;
  }
  return value;
}

/// For each part, whether it closes its question (a closing rule follows it).
/// Parts are grouped by the question number in their label; a part without a
/// number (sub-question ب) belongs to the current question.
List<bool> questionEndFlags(List<ExamPart> parts) {
  final flags = List<bool>.filled(parts.length, false);
  var current = 1;
  for (var i = 0; i < parts.length; i++) {
    final n = partQuestionNumber(parts[i].label);
    if (n != null) current = n;
    final next = i + 1 < parts.length ? partQuestionNumber(parts[i + 1].label) : null;
    flags[i] = i == parts.length - 1 || (next != null && next != current);
  }
  return flags;
}
const chapters = <int, List<String>>{
  1: ['خواص المادة', 'الذرات والعناصر والمركبات', 'ترتيب العناصر وأصنافها', 'التفاعلات الكيميائية والتعبير عنها'],
  2: ['العناصر والترابط الكيميائي', 'المركبات الكيميائية', 'الصيغ والتفاعلات الكيميائية', 'المحاليل', 'الحوامض والقواعد', 'الدلائل الكيميائية والأملاح'],
};

class BankItem {
  BankItem({required this.id, required this.grade, required this.type, required this.chapter,
    required this.page, required this.text, required this.answer, required this.source,
    this.sourceKind = 'book'});
  final String id, type, text, answer, source, sourceKind;
  final int grade, chapter, page;
  factory BankItem.fromJson(Map<String, dynamic> j) => BankItem(
    id: j['id'] as String, grade: j['grade'] as int, type: j['type'] as String,
    chapter: j['chapter'] as int, page: j['page'] as int, text: j['text'] as String,
    answer: j['answer'] as String, source: j['source'] as String,
    sourceKind: j['sourceKind'] as String? ?? 'book');
  Map<String, dynamic> toJson() => {'id': id, 'grade': grade, 'type': type, 'chapter': chapter,
    'page': page, 'text': text, 'answer': answer, 'source': source, 'sourceKind': sourceKind};
  BankItem edit({String? text, String? answer}) => BankItem(id: id, grade: grade, type: type,
    chapter: chapter, page: page, text: text ?? this.text, answer: answer ?? this.answer,
    source: source == 'إضافة يدوية' || source.endsWith(' (معدّل)') ? source : '$source (معدّل)', sourceKind: sourceKind);
}

class ExamPart {
  ExamPart({required this.type, required this.label, required this.count, required this.marks, required this.items, this.columns = 0});
  String type, label;
  // Zero selects the type-aware automatic layout; otherwise use 1–3 columns.
  int count, marks, columns;
  List<BankItem> items;
  factory ExamPart.fromJson(Map<String, dynamic> j) => ExamPart(type: j['type'] as String,
    label: j['label'] as String, count: j['count'] as int, marks: j['marks'] as int,
    columns: ((j['columns'] as num?)?.toInt() ?? 0).clamp(0, 3),
    items: (j['items'] as List).map((x) => BankItem.fromJson(Map<String, dynamic>.from(x as Map))).toList());
  int get layoutColumns {
    if (columns >= 1 && columns <= 3) return columns;
    if (type == 'def' || type == 'formula' || type == 'symbol') return 3;
    if (type == 'fill') return 1;
    if (type == 'formulaCheck') return 2;
    if (items.length == 1) return 1;
    if (items.any((item) => item.text.length > 110 || item.text.contains('\n'))) return 1;
    return 2;
  }
  Map<String, dynamic> toJson() => {'type': type, 'label': label, 'count': count, 'columns': columns,
    'marks': marks, 'items': items.map((e) => e.toJson()).toList()};
}

class ExamPaper {
  static const String defaultFooter1 = 'مع تمنياتنا لكم بالنجاح والتوفيق';
  static const String defaultFooter2 = 'لجنة الكيمياء';
  static const double compactLineSpacing = 1.05;
  static const double compactQuestionSpacing = 2;
  static const double defaultColumnSpacing = 10;

  ExamPaper({required this.id, required this.grade, required this.term, required this.selectedChapters,
    required this.parts, required this.title, this.name = '', this.school = 'إدارة متوسطة',
    this.year = '٢٠٢٥ – ٢٠٢٦', this.duration = 'ساعة ونصف',
    this.note = 'الإجابة عن أربعة أسئلة فقط، لكل سؤال ٢٥ درجة.', this.footer1 = defaultFooter1, this.footer2 = defaultFooter2, this.sourceScope = 'all',
    this.teacherRight = '', this.teacherLeft = '',
    this.font = 'Cairo', this.fontSize = 14, this.lineSpacing = compactLineSpacing, this.questionSpacing = compactQuestionSpacing, this.columnSpacing = defaultColumnSpacing,
    this.stale = false, this.updated = 0});
  String id, term, title, name, school, year, duration, note, sourceScope, font, footer1, footer2, teacherRight, teacherLeft;
  int grade, updated;
  double fontSize, lineSpacing, questionSpacing, columnSpacing;
  bool stale;
  List<int> selectedChapters;
  List<ExamPart> parts;
  factory ExamPaper.fromJson(Map<String, dynamic> j) => ExamPaper(
    id: j['id'] as String, grade: j['grade'] as int, term: j['term'] as String,
    selectedChapters: (j['selectedChapters'] as List).cast<int>(),
    parts: (j['parts'] as List).map((x) => ExamPart.fromJson(Map<String, dynamic>.from(x as Map))).toList(),
    title: j['title'] as String, name: j['name'] as String? ?? '', school: j['school'] as String? ?? '',
    year: j['year'] as String? ?? '', duration: j['duration'] as String? ?? '', note: j['note'] as String? ?? '',
    footer1: j['footer1'] as String? ?? defaultFooter1, footer2: j['footer2'] as String? ?? defaultFooter2,
    teacherRight: j['teacherRight'] as String? ?? '', teacherLeft: j['teacherLeft'] as String? ?? '',
    sourceScope: j['sourceScope'] as String? ?? 'all', font: j['font'] as String? ?? 'Cairo',
    fontSize: (j['fontSize'] as num?)?.toDouble() ?? 14,
    lineSpacing: (j['lineSpacing'] as num?)?.toDouble() ?? compactLineSpacing,
    questionSpacing: (j['questionSpacing'] as num?)?.toDouble() ?? compactQuestionSpacing,
    columnSpacing: (j['columnSpacing'] as num?)?.toDouble() ?? defaultColumnSpacing,
    stale: j['stale'] as bool? ?? false, updated: j['updated'] as int? ?? 0);
  Map<String, dynamic> toJson() => {'id': id, 'grade': grade, 'term': term,
    'selectedChapters': selectedChapters, 'parts': parts.map((e) => e.toJson()).toList(),
    'title': title, 'name': name, 'school': school, 'year': year, 'duration': duration, 'note': note,
    'sourceScope': sourceScope, 'font': font, 'fontSize': fontSize, 'lineSpacing': lineSpacing,
    'questionSpacing': questionSpacing, 'columnSpacing': columnSpacing, 'footer1': footer1, 'footer2': footer2, 'stale': stale, 'updated': updated, 'teacherRight': teacherRight, 'teacherLeft': teacherLeft};
  ExamPaper copy() => ExamPaper.fromJson(jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>);
}

class ExamBank {
  ExamBank({required this.items, required this.templates});
  final List<BankItem> items;
  final Map<String, dynamic> templates;
  factory ExamBank.fromJson(Map<String, dynamic> j) => ExamBank(
    items: (j['items'] as List).map((e) => BankItem.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
    templates: Map<String, dynamic>.from(j['templates'] as Map));

  List<int> defaultChapters(int grade, String term) => List<int>.generate(chapters[grade]!.length, (i) => i + 1)
      .where((c) => term == 'final' || c <= (grade == 1 ? 2 : 3)).toList();

  ExamPaper create(int grade, String term) {
    final parts = (templates['$grade'] as List).map((raw) {
      final v = raw as List;
      return ExamPart(type: v[0] as String, label: v[1] as String,
          count: v[2] as int, marks: v[3] as int, items: []);
    }).toList();
    return ExamPaper(id: '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 20)}',
      grade: grade, term: term, title: term == 'mid' ? 'أسئلة امتحان نصف السنة' : 'أسئلة امتحان نهاية السنة',
      selectedChapters: defaultChapters(grade, term), parts: parts);
  }

  List<BankItem> eligible(ExamPaper paper, {String? type}) => items.where((q) =>
    q.grade == paper.grade && (type == null || q.type == type) && paper.selectedChapters.contains(q.chapter) &&
    (paper.sourceScope == 'all' || q.sourceKind == paper.sourceScope)).toList();

  static String normalized(String s) => s.replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll(RegExp('[ًٌٍَُِّْـ]'), '').replaceFirst(RegExp(r'^ما المقصود ب'), '')
      .replaceAll(RegExp(r'[؟?!:،.]+$'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

  void generate(ExamPaper paper, {Random? random}) {
    final rnd = random ?? Random();
    final usedIds = <String>{}, usedText = <String>{};
    for (final part in paper.parts) {
      final pool = eligible(paper, type: part.type)..shuffle(rnd);
      final chosen = <BankItem>[];
      for (final q in pool) {
        if (usedIds.contains(q.id) || usedText.contains(normalized(q.text))) continue;
        chosen.add(q); usedIds.add(q.id); usedText.add(normalized(q.text));
        if (chosen.length >= part.count) break;
      }
      part.items = chosen;
    }
    paper.stale = false;
  }
}
