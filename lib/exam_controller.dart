import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'exam_model.dart';

class ExamController extends ChangeNotifier {
  ExamController(this.bank, this.preferences) {
    final raw = preferences.getString('chemistry_papers_v1');
    if (raw != null) {
      try {
        papers = (jsonDecode(raw) as List).map((x) => ExamPaper.fromJson(Map<String, dynamic>.from(x as Map))).toList();
      } catch (_) { papers = []; }
    }
  }
  final ExamBank bank;
  final SharedPreferences preferences;
  List<ExamPaper> papers = [];
  ExamPaper? current;
  final _undo = <ExamPaper>[], _redo = <ExamPaper>[];
  Timer? _timer;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void create(int grade, String term) {
    current = bank.create(grade, term);
    bank.generate(current!);
    _undo.clear(); _redo.clear(); _persist(); notifyListeners();
  }
  void open(ExamPaper paper) { current = paper.copy(); _undo.clear(); _redo.clear(); notifyListeners(); }
  void edit(void Function(ExamPaper paper) operation) {
    if (current == null) return;
    _undo.add(current!.copy()); if (_undo.length > 40) _undo.removeAt(0);
    _redo.clear(); operation(current!); _persist(); notifyListeners();
  }
  void generate() => edit((paper) => bank.generate(paper));
  void undo() { if (!canUndo || current == null) return; _redo.add(current!.copy()); current = _undo.removeLast(); _persist(); notifyListeners(); }
  void redo() { if (!canRedo || current == null) return; _undo.add(current!.copy()); current = _redo.removeLast(); _persist(); notifyListeners(); }
  void remove(String id) { papers.removeWhere((p) => p.id == id); if (current?.id == id) current = null; _write(); notifyListeners(); }
  void duplicate(ExamPaper paper) {
    final copy = paper.copy(); copy.id = '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 20)}';
    copy.name = '${copy.name.isEmpty ? copy.title : copy.name} - نسخة'; copy.updated = DateTime.now().millisecondsSinceEpoch;
    papers.insert(0, copy); _write(); notifyListeners();
  }
  void rename(ExamPaper paper, String value) {
    final index = papers.indexWhere((p) => p.id == paper.id);
    if (index < 0) return;
    papers[index].name = value.trim(); papers[index].updated = DateTime.now().millisecondsSinceEpoch;
    if (current?.id == paper.id) current!.name = value.trim();
    _write(); notifyListeners();
  }
  String backup() => jsonEncode({'format': 'chemistry-flutter-papers', 'version': 1,
    'papers': papers.map((p) => p.toJson()).toList()});

  ImportSummary restore(String raw, {required bool replace}) {
    if (utf8.encode(raw).length > 5 * 1024 * 1024) throw const FormatException('ملف النسخة كبير جداً');
    final data = jsonDecode(raw);
    if (data is! Map || data['format'] != 'chemistry-flutter-papers' || data['version'] != 1 || data['papers'] is! List) {
      throw const FormatException('تنسيق النسخة غير صالح');
    }
    final list = data['papers'] as List;
    if (list.length > 500) throw const FormatException('عدد الأوراق كبير جداً');
    final imported = <ExamPaper>[];
    final ids = <String>{};
    for (final rawPaper in list) {
      final paper = ExamPaper.fromJson(Map<String, dynamic>.from(rawPaper as Map));
      if (paper.id.isEmpty || paper.id.length > 200 || !ids.add(paper.id) || !gradeNames.containsKey(paper.grade) ||
          !['mid', 'final'].contains(paper.term) || !['all', 'book', 'handout'].contains(paper.sourceScope) ||
          paper.parts.isEmpty || paper.parts.length > 24 || paper.title.length > 2000 || paper.footer1.length > 500 || paper.footer2.length > 500 || paper.teacherRight.length > 200 || paper.teacherLeft.length > 200 || !['Cairo', 'Amiri'].contains(paper.font) ||
          paper.fontSize < 10 || paper.fontSize > 22 || paper.lineSpacing < 0.8 || paper.lineSpacing > 2.6 ||
          paper.selectedChapters.any((x) => x < 1 || x > chapters[paper.grade]!.length) ||
          paper.parts.any((part) => part.items.length > 100 || part.label.length > 2000 || part.count < 0 || part.count > 100 ||
            part.marks < 0 || part.marks > 100 || part.items.any((item) => item.text.length > 10000 || item.answer.length > 10000))) {
        throw const FormatException('تحتوي النسخة على ورقة غير صالحة');
      }
      imported.add(paper);
    }
    var added = 0, updated = 0, unchanged = 0;
    final byId = <String, ExamPaper>{for (final paper in (replace ? <ExamPaper>[] : papers)) paper.id: paper};
    for (final paper in imported) {
      final previous = byId[paper.id];
      if (previous == null) { byId[paper.id] = paper; added++; }
      else if (paper.updated > previous.updated) { byId[paper.id] = paper; updated++; }
      else { unchanged++; }
    }
    papers = byId.values.toList(); current = null; _undo.clear(); _redo.clear(); _write(); notifyListeners();
    return ImportSummary(added, updated, unchanged);
  }

  List<BankItem> candidates(int partIndex, int itemIndex, {String query = ''}) {
    final paper = current!;
    final used = <String>{};
    for (var i = 0; i < paper.parts.length; i++) {
      for (var j = 0; j < paper.parts[i].items.length; j++) {
        if (i != partIndex || j != itemIndex) used.add(ExamBank.normalized(paper.parts[i].items[j].text));
      }
    }
    final needle = ExamBank.normalized(query);
    return bank.eligible(paper, type: paper.parts[partIndex].type).where((q) =>
      !used.contains(ExamBank.normalized(q.text)) &&
      ExamBank.normalized('${q.text} ${q.answer}').contains(needle)).toList();
  }
  void _persist() {
    if (current == null) return;
    current!.updated = DateTime.now().millisecondsSinceEpoch;
    final index = papers.indexWhere((p) => p.id == current!.id);
    if (index < 0) { papers.insert(0, current!.copy()); } else { papers[index] = current!.copy(); }
    _timer?.cancel(); _timer = Timer(const Duration(milliseconds: 400), () => unawaited(_write()));
  }
  Future<void> _write() async { await preferences.setString('chemistry_papers_v1', jsonEncode(papers.map((p) => p.toJson()).toList())); }
  @override
  void dispose() { _timer?.cancel(); unawaited(_write()); super.dispose(); }
}

class ImportSummary {
  const ImportSummary(this.added, this.updated, this.unchanged);
  final int added, updated, unchanged;
}
