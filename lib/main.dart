import 'dart:async';
import 'dart:ui' show FontLoader;
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'exam_controller.dart';
import 'exam_exports.dart';
import 'exam_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final raw = await rootBundle.loadString('assets/content/chemistry_bank.json');
  final bank = ExamBank.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  final prefs = await SharedPreferences.getInstance();
  runApp(ChemistryApp(controller: ExamController(bank, prefs)));
}

class ChemistryApp extends StatelessWidget {
  const ChemistryApp({super.key, required this.controller});
  final ExamController controller;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'الكيمياء للمتوسط', debugShowCheckedModeBanner: false,
    locale: const Locale('ar'), supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
    theme: ThemeData(useMaterial3: true, fontFamily: 'Cairo', scaffoldBackgroundColor: const Color(0xfff6f8fb),
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff154c79)),
      cardTheme: const CardThemeData(elevation: 0, color: Colors.white)),
    home: HomeScreen(controller: controller),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.controller});
  final ExamController controller;
  @override State<HomeScreen> createState() => _HomeScreenState();
}
class _HomeScreenState extends State<HomeScreen> {
  int grade = 1;
  @override void initState() { super.initState(); final savedGrade = widget.controller.preferences.getInt('chemistry_grade'); grade = gradeNames.containsKey(savedGrade) ? savedGrade! : 1; }
  void openComposer() => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ComposerScreen(controller: widget.controller)));
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الكيمياء للمتوسط'), actions: [
      PopupMenuButton<int>(tooltip: 'اختيار الصف', initialValue: grade,
        onSelected: (v) { setState(() => grade = v); widget.controller.preferences.setInt('chemistry_grade', v); },
        itemBuilder: (_) => [for (final e in gradeNames.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
        child: Padding(padding: const EdgeInsets.all(12), child: Center(child: Text(gradeNames[grade]!)))),
    ]),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(colors: [Color(0xff10395c), Color(0xff1b6594)])),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('أهلاً بك في مساحتك الدراسية', style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 8), Text('الكيمياء · ${gradeNames[grade]}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 21, color: Colors.white)),
          const Text('مولّد أسئلة للمدرّس والطالب', style: TextStyle(color: Colors.white70)),
        ])),
      const SizedBox(height: 26), const Text('أدوات المدرّس والامتحانات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const SizedBox(height: 10),
      Card(child: ListTile(leading: const Icon(Icons.description_outlined), title: const Text('مولّد أسئلة الكيمياء'),
        subtitle: const Text('نصف السنة أو نهايتها، بالترتيب المستند إلى صورة صفك'),
        trailing: const Icon(Icons.chevron_left), onTap: () async {
          final term = await showDialog<String>(context: context, builder: (ctx) => SimpleDialog(title: const Text('نوع الامتحان'), children: [
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'mid'), child: const Text('نصف السنة')),
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'final'), child: const Text('نهاية السنة')),
          ]));
          if (term == null || !context.mounted) return;
          widget.controller.create(grade, term); openComposer();
        })),
      Card(child: ListTile(leading: const Icon(Icons.bookmarks_outlined), title: const Text('أسئلتي المحفوظة'),
        subtitle: const Text('فتح الورقة أو نسخها أو إعادة تسميتها أو حذفها'), trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SavedScreen(controller: widget.controller, grade: grade))))),
      const SizedBox(height: 16), const Card(child: Padding(padding: EdgeInsets.all(16), child: Text(
        'قالب نهاية السنة يستخدم التصميم والترتيب والمنطوق نفسيهما في صورة الصف، مع تغيير العنوان والنطاق. الأسئلة تدريبية تحتاج إلى مراجعة المدرّس.'))),
    ]),
  );
}

class SavedScreen extends StatelessWidget {
  const SavedScreen({super.key, required this.controller, required this.grade});
  final ExamController controller; final int grade;
  @override Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('أسئلتي المحفوظة'), actions: [
    PopupMenuButton<String>(tooltip: 'النسخ الاحتياطي', onSelected: (action) async {
      try {
        if (action == 'export') {
          final result = await ExamExports.save(Uint8List.fromList(utf8.encode(controller.backup())), 'chemistry-backup', 'json', 'application/json');
          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
        } else {
          final file = await openFile(acceptedTypeGroups: [const XTypeGroup(label: 'JSON', extensions: ['json'], mimeTypes: ['application/json'])]);
          if (file == null || !context.mounted) return;
          final raw = await file.readAsString();
          if (!context.mounted) return;
          final mode = await showDialog<String>(context: context, builder: (ctx) => SimpleDialog(title: const Text('طريقة الاستعادة'), children: [
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'merge'), child: const Text('دمج مع الأوراق الموجودة')),
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'replace'), child: const Text('استبدال جميع الأوراق')),
          ]));
          if (mode == null || !context.mounted) return;
          if (mode == 'replace' && !await confirm(context, 'سيتم حذف الأوراق الحالية واستبدالها بالنسخة. متابعة؟')) return;
          final summary = controller.restore(raw, replace: mode == 'replace');
          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('جديدة: ${summary.added} · محدّثة: ${summary.updated} · دون تغيير: ${summary.unchanged}')));
        }
      } catch (e) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر التعامل مع النسخة: $e')));
      }
    }, itemBuilder: (_) => const [PopupMenuItem(value: 'export', child: Text('تصدير نسخة الأوراق')),
      PopupMenuItem(value: 'import', child: Text('استعادة نسخة الأوراق'))]),
  ]),
    body: AnimatedBuilder(animation: controller, builder: (context, _) {
      final papers = controller.papers.where((p) => p.grade == grade).toList();
      if (papers.isEmpty) return const Center(child: Text('لا توجد أوراق محفوظة لهذا الصف.'));
      return ListView.builder(itemCount: papers.length, itemBuilder: (context, i) {
        final paper = papers[i];
        return Card(child: ListTile(title: Text(paper.name.isEmpty ? paper.title : paper.name),
          subtitle: Text('${gradeNames[grade]} · ${DateTime.fromMillisecondsSinceEpoch(paper.updated).toLocal().toString().split('.').first}'),
          onTap: () { controller.open(paper); Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ComposerScreen(controller: controller))); },
          trailing: PopupMenuButton<String>(onSelected: (action) async {
            if (action == 'copy') controller.duplicate(paper);
            if (action == 'rename') {
              final name = await editSingle(context, 'اسم الورقة', paper.name.isEmpty ? paper.title : paper.name);
              if (name != null) controller.rename(paper, name);
            }
            if (action == 'delete' && context.mounted && await confirm(context, 'حذف الورقة؟')) controller.remove(paper.id);
          }, itemBuilder: (_) => const [PopupMenuItem(value: 'rename', child: Text('إعادة التسمية')),
            PopupMenuItem(value: 'copy', child: Text('نسخ')), PopupMenuItem(value: 'delete', child: Text('حذف'))])));
      });
    }));
}

Future<bool> confirm(BuildContext context, String message) async => await showDialog<bool>(context: context,
  builder: (ctx) => AlertDialog(content: Text(message), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('متابعة'))])) ?? false;

// A dialog's result is returned as soon as it is popped, before its exit
// animation unmounts the text fields. Wait for the route to be disposed before
// disposing their controllers or rebuilding the underlying screen.
Future<T?> showEditorDialog<T>(BuildContext context, WidgetBuilder builder) async {
  final route = DialogRoute<T>(context: context, builder: builder);
  final result = await Navigator.of(context, rootNavigator: true).push(route);
  await route.completed;
  return result;
}

Future<String?> editSingle(BuildContext context, String title, String value) async {
  final c = TextEditingController(text: value);
  final result = await showEditorDialog<String>(context, (ctx) => AlertDialog(title: Text(title),
    content: TextField(controller: c, maxLines: null), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
      FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('حفظ'))]));
  c.dispose(); return result;
}

class ComposerScreen extends StatefulWidget {
  const ComposerScreen({super.key, required this.controller});
  final ExamController controller;
  @override State<ComposerScreen> createState() => _ComposerScreenState();
}
class _ComposerScreenState extends State<ComposerScreen> {
  bool answers = false, busy = false;
  // Interactive sheet preview: zoom, fit-to-sheet, and tap-to-edit inside the sheet.
  static const double _pageWidth = 794;
  static const double _pageHeight = 1123;
  final TransformationController _sheetTx = TransformationController(Matrix4.identity());
  final GlobalKey _sheetKey = GlobalKey();
  String? _pagesSig;
  bool _sheetFontsReady = false;
  List<List<Widget>>? _pagesCache;
  Size? _sheetViewport;
  bool _zoomInitialized = false;
  bool _sheetEditMode = false;
  String? _editingKey;
  TextEditingController? _editController;
  String? _openTool;
  double? _draftFontSize, _draftLineGap, _draftQuestionSpacing, _draftColumnSpacing;

  @override
  void initState() {
    super.initState();
    _sheetTx.addListener(() { if (mounted) setState(() {}); });
    unawaited(_loadSheetFonts());
  }

  // Sheet pages are measured with TextPainter and cached. Measuring before
  // the sheet font has loaded would bake fallback-font line wraps into the
  // cache while later frames render with the real font, overflowing the
  // fixed-height page. Load both sheet fonts explicitly and only then mark
  // the measurement as font-ready (the readiness is part of the pages
  // signature), so cached pages always use final font metrics.
  Future<void> _loadSheetFonts() async {
    try {
      Future<void> loadFamily(String family, List<String> assets) async {
        final loader = FontLoader(family);
        for (final asset in assets) {
          loader.addFont(rootBundle.load(asset));
        }
        await loader.load();
      }

      await Future.wait([
        loadFamily('Cairo', const ['assets/Cairo-Regular.ttf', 'assets/Cairo-Bold.ttf']),
        loadFamily('Amiri', const ['assets/Amiri-Regular.ttf', 'assets/Amiri-Bold.ttf']),
      ]);
    } catch (_) {
      return; // The pubspec-declared fonts remain the fallback, as before.
    }
    if (mounted) setState(() => _sheetFontsReady = true);
  }

  @override
  void dispose() {
    final key = _editingKey;
    final ctrl = _editController;
    _editingKey = null;
    _editController = null;
    if (key != null && ctrl != null) unawaited(_applySheetEdit(key, ctrl.text, askConfirm: false));
    ctrl?.dispose();
    _sheetTx.dispose();
    super.dispose();
  }

  double get _sheetZoom => _sheetTx.value.getMaxScaleOnAxis();

  Size _sheetLayoutSize() {
    final box = _sheetKey.currentContext?.findRenderObject() as RenderBox?;
    return (box != null && box.hasSize) ? box.size : const Size(_pageWidth + 24, _pageHeight + 12);
  }

  void _setSheetZoom(double scale) {
    final zoom = scale.clamp(0.1, 4.0).toDouble();
    final vp = _sheetViewport;
    if (vp == null) {
      _sheetTx.value = Matrix4.identity()..scale(zoom);
    } else {
      final size = _sheetLayoutSize();
      _sheetTx.value = Matrix4.identity()
        ..translate(vp.width / 2, vp.height / 2)
        ..scale(zoom)
        ..translate(-size.width / 2, -size.height / 2);
    }
  }

  void _zoomBy(double delta) => _setSheetZoom(_sheetZoom + delta);

  void _fitSheetWidth() {
    final vp = _sheetViewport;
    if (vp == null || vp.width <= 16) return;
    _setSheetZoom((vp.width - 16) / _sheetLayoutSize().width);
  }

  void _fitSheetPage() {
    final vp = _sheetViewport;
    if (vp == null || vp.width <= 16 || vp.height <= 16) return;
    final size = _sheetLayoutSize();
    final byWidth = (vp.width - 16) / size.width;
    final byHeight = (vp.height - 16) / size.height;
    _setSheetZoom(byWidth < byHeight ? byWidth : byHeight);
  }
  ExamController get c => widget.controller;
  Future<void> runExport(String type) async {
    if (busy || c.current == null) return;
    if (c.current!.stale && !await confirm(context, 'تغيّر النطاق بعد التوليد. تصدير الورقة الحالية رغم ذلك؟')) return;
    if (!mounted) return;
    setState(() => busy = true);
    try {
      final paper = c.current!.copy();
      String result;
      if (type == 'word') {
        result = await ExamExports.save(ExamExports.docx(paper, answers: answers), 'chemistry-exam', 'docx', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document');
      } else if (type == 'png') {
        result = await ExamExports.images(paper, answers: answers);
      } else {
        result = await ExamExports.save(await ExamExports.pdf(paper, answers: answers), 'chemistry-exam', 'pdf', 'application/pdf');
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر التصدير: $e')));
    } finally { if (mounted) setState(() => busy = false); }
  }
  @override Widget build(BuildContext context) => AnimatedBuilder(animation: c, builder: (context, _) {
    final p = c.current;
    if (p == null) return const Scaffold(body: Center(child: Text('لا توجد ورقة مفتوحة')));
    return DefaultTabController(length: 2, child: Scaffold(
      appBar: AppBar(title: Text(p.name.isEmpty ? 'مولّد الأسئلة' : p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        actions: [IconButton(tooltip: 'تراجع', onPressed: c.canUndo ? c.undo : null, icon: const Icon(Icons.undo)),
          IconButton(tooltip: 'إعادة', onPressed: c.canRedo ? c.redo : null, icon: const Icon(Icons.redo)),
          PopupMenuButton<String>(tooltip: 'تصدير', enabled: !busy, onSelected: runExport, itemBuilder: (_) => const [
            PopupMenuItem(value: 'pdf', child: Text('حفظ أو مشاركة PDF')), PopupMenuItem(value: 'word', child: Text('حفظ أو مشاركة Word')),
            PopupMenuItem(value: 'png', child: Text('صور PNG لكل صفحة'))])],
        bottom: const TabBar(tabs: [Tab(icon: Icon(Icons.edit_note), text: 'تحرير'), Tab(icon: Icon(Icons.visibility_outlined), text: 'معاينة')])) ,
      // While zoomed in, horizontal drags pan the sheet and must never page
      // between the editor and preview tabs.
      body: TabBarView(physics: _sheetZoom > 1.001 ? const NeverScrollableScrollPhysics() : null,
        children: [editor(p), preview(p)]),
    ));
  });
  Widget editor(ExamPaper p) {
    final available = c.bank.eligible(p).length;
    final shortages = p.parts.where((part) => part.items.length < part.count).length;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(color: const Color(0xffe6f1f8), child: Padding(padding: const EdgeInsets.all(14), child: Text(
        'القالب مستند إلى صورة ${gradeNames[p.grade]} لنصف السنة؛ يُستخدم الترتيب والمنطوق نفسهما لنهاية السنة حسب طلبك. البنود تدريبية ويجب مراجعتها.'))),
      if (p.stale) const Card(color: Color(0xfffff0d4), child: Padding(padding: EdgeInsets.all(12), child: Text('تغيّر النطاق؛ أعد التوليد لتحديث الورقة.'))),
      Card(child: ExpansionTile(initiallyExpanded: true, title: const Text('١. نوع الامتحان والنطاق'), childrenPadding: const EdgeInsets.all(14), children: [
        DropdownButtonFormField<String>(value: p.term, isExpanded: true, decoration: const InputDecoration(labelText: 'نوع الامتحان'),
          items: const [DropdownMenuItem(value: 'mid', child: Text('نصف السنة')), DropdownMenuItem(value: 'final', child: Text('نهاية السنة'))],
          onChanged: (v) { if (v == null || v == p.term) return; c.edit((paper) {
            paper.term = v; paper.title = v == 'mid' ? 'أسئلة امتحان نصف السنة' : 'أسئلة امتحان نهاية السنة';
            paper.selectedChapters = c.bank.defaultChapters(paper.grade, v); paper.stale = true;
          }); }),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(value: p.sourceScope, isExpanded: true, decoration: const InputDecoration(labelText: 'مصدر الأسئلة'),
          items: const [DropdownMenuItem(value: 'all', child: Text('الكتاب والملزمة')), DropdownMenuItem(value: 'book', child: Text('الكتاب فقط')),
            DropdownMenuItem(value: 'handout', child: Text('الملزمة فقط'))],
          onChanged: (v) { if (v != null && v != p.sourceScope) c.edit((paper) { paper.sourceScope = v; paper.stale = true; }); }),
        const SizedBox(height: 10), const Align(alignment: Alignment.centerRight, child: Text('اختر الفصول الداخلة؛ النطاق الافتراضي مقترح ويمكن تغييره.')),
        for (var i = 0; i < chapters[p.grade]!.length; i++)
          CheckboxListTile(dense: true, title: Text(chapters[p.grade]![i]), value: p.selectedChapters.contains(i + 1),
            onChanged: (v) => c.edit((paper) {
              if (v == true) { if (!paper.selectedChapters.contains(i + 1)) paper.selectedChapters.add(i + 1); }
              else { paper.selectedChapters.remove(i + 1); } paper.stale = true;
            })),
        Text('$available بنداً في النطاق · ${shortages == 0 ? 'الفقرات مكتملة' : '$shortages فقرات غير مكتملة'}'),
        const SizedBox(height: 8), FilledButton.icon(onPressed: () async {
          if (p.selectedChapters.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اختر فصلاً واحداً على الأقل.'))); return; }
          if (await confirm(context, 'إعادة توليد البنود؟ ستُستبدل الأسئلة الحالية.')) c.generate();
        }, icon: const Icon(Icons.autorenew), label: const Text('توليد الأسئلة')),
      ])),
      Card(child: ListTile(leading: const Icon(Icons.tune), title: const Text('٢. الترويسة والخط والتباعد'),
        subtitle: const Text('اسم المدرسة والوقت والعنوان والخط'), trailing: const Icon(Icons.chevron_left), onTap: () => editHeader(p))),
      const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('٣. تحرير الأسئلة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17))),
      for (var i = 0; i < p.parts.length; i++) partCard(p, i),
      Align(alignment: Alignment.centerRight, child: TextButton.icon(key: const ValueKey('add-part-button'),
        onPressed: () => addPart(p), icon: const Icon(Icons.add), label: const Text('إضافة فقرة جديدة'))),
      Card(child: ListTile(leading: const Icon(Icons.search), title: const Text('٤. البحث في بنك الأسئلة'),
        subtitle: Text('$available بنداً في النطاق المختار'), onTap: () => showBank(p))),
      const SizedBox(height: 30),
    ]);
  }

  Widget partCard(ExamPaper p, int index) {
    final part = p.parts[index];
    return Card(child: ExpansionTile(key: ValueKey('${p.id}-$index'), title: Text(part.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
      subtitle: Text('${part.marks} درجات · ${part.items.length} من ${part.count}'), childrenPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), children: [
        Row(children: [
          const SizedBox(width: 4),
          Expanded(child: Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => editPart(index), icon: const Icon(Icons.edit_outlined), label: const Text('تعديل عنوان الفقرة ودرجاتها')))),
          IconButton(key: ValueKey('delete-part-$index'), icon: const Icon(Icons.delete_outline), tooltip: 'حذف الفقرة', onPressed: () async {
            if (p.parts.length <= 1) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('يجب أن تبقى فقرة واحدة على الأقل في الورقة.'))); return; }
            if (await confirm(context, 'حذف هذه الفقرة وبنودها من الورقة؟')) c.edit((paper) => paper.parts.removeAt(index));
          }),
        ]),
        if (part.items.length < part.count) const Text('لا توجد بنود كافية ضمن النطاق. وسّع النطاق أو أضف يدوياً.', style: TextStyle(color: Colors.red)),
        for (var j = 0; j < part.items.length; j++) ListTile(
          title: Text('${j + 1}- ${part.items[j].text}'), subtitle: Text('${part.items[j].source} · صفحة PDF ${part.items[j].page}\nالإجابة: ${part.items[j].answer}'),
          isThreeLine: true, trailing: PopupMenuButton<String>(onSelected: (action) {
            if (action == 'edit') editItem(index, j);
            if (action == 'source') openSource(context, part.items[j]);
            if (action == 'choose') chooseItem(index, j);
            if (action == 'random') {
              final options = c.candidates(index, j);
              if (options.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لا يوجد بديل في النطاق المحدد.'))); return; }
              final chosen = options[Random().nextInt(options.length)]; c.edit((paper) => paper.parts[index].items[j] = chosen);
            }
            if (action == 'delete') c.edit((paper) => paper.parts[index].items.removeAt(j));
          }, itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('تحرير البند والإجابة')),
            PopupMenuItem(value: 'choose', child: Text('اختيار بديل من البنك')), PopupMenuItem(value: 'source', child: Text('فتح صفحة المصدر')), PopupMenuItem(value: 'random', child: Text('بديل عشوائي')),
            PopupMenuItem(value: 'delete', child: Text('حذف'))])),
        Wrap(spacing: 8, children: [TextButton.icon(onPressed: () => chooseItem(index, -1), icon: const Icon(Icons.library_add_outlined), label: const Text('إضافة من البنك')),
          TextButton.icon(onPressed: () => editItem(index, -1), icon: const Icon(Icons.add), label: const Text('إضافة يدوية'))]),
      ]));
  }

  Future<void> editHeader(ExamPaper p) async {
    final school = TextEditingController(text: p.school), title = TextEditingController(text: p.title),
      year = TextEditingController(text: p.year), duration = TextEditingController(text: p.duration), note = TextEditingController(text: p.note),
      teacherRight = TextEditingController(text: p.teacherRight), teacherLeft = TextEditingController(text: p.teacherLeft);
    final result = await showEditorDialog<bool>(context, (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
      title: const Text('الترويسة'), content: SizedBox(width: 460, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: school, decoration: const InputDecoration(labelText: 'المدرسة')),
        TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان الامتحان')),
        TextField(controller: year, decoration: const InputDecoration(labelText: 'السنة الدراسية')),
        TextField(controller: duration, decoration: const InputDecoration(labelText: 'الوقت')),
        TextField(controller: note, maxLines: null, textAlign: TextAlign.center, decoration: const InputDecoration(labelText: 'الملاحظة')),
        TextField(key: const ValueKey('teacher-right-field'), controller: teacherRight, decoration: const InputDecoration(labelText: 'اسم المدرس (يمين الورقة)')),
        TextField(key: const ValueKey('teacher-left-field'), controller: teacherLeft, decoration: const InputDecoration(labelText: 'اسم المدرس الثاني (يسار الورقة)')),
      ]))), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ'))])));
    if (result == true) c.edit((paper) { paper.school = school.text; paper.title = title.text; paper.year = year.text;
      paper.duration = duration.text; paper.note = note.text; paper.teacherRight = teacherRight.text; paper.teacherLeft = teacherLeft.text; });
    school.dispose(); title.dispose(); year.dispose(); duration.dispose(); note.dispose(); teacherRight.dispose(); teacherLeft.dispose();
  }

  Future<void> addPart(ExamPaper p) async {
    var type = 'explain';
    final label = TextEditingController(text: partTypeStems[type]);
    final count = TextEditingController(text: '1');
    final marks = TextEditingController(text: '5');
    final result = await showEditorDialog<bool>(context, (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(title: const Text('إضافة فقرة جديدة'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(key: const ValueKey('add-part-type-dropdown'), value: type, isExpanded: true,
          decoration: const InputDecoration(labelText: 'نوع الفقرة'),
          items: [for (final e in partTypeNames.entries) DropdownMenuItem(value: e.key, child: Text('${e.value} (${e.key})'))],
          onChanged: (v) => update(() { type = v ?? type;
            if (label.text.trim().isEmpty || partTypeStems.values.contains(label.text.trim())) label.text = partTypeStems[type] ?? ''; })),
        TextField(controller: label, maxLines: null, decoration: const InputDecoration(labelText: 'التعليمات')),
        TextField(controller: count, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد البنود المطلوبة')),
        TextField(controller: marks, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الدرجات')),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة'))])));
    if (result == true) {
      final newPart = ExamPart(type: type, label: label.text.trim(), count: (int.tryParse(count.text) ?? 1).clamp(1, 50).toInt(),
        marks: (int.tryParse(marks.text) ?? 5).clamp(0, 100).toInt(), items: []);
      c.edit((paper) => paper.parts.add(newPart));
    }
    label.dispose(); count.dispose(); marks.dispose();
  }

  Future<void> editPart(int index) async {
    final part = c.current!.parts[index];
    final title = TextEditingController(text: part.label), marks = TextEditingController(text: '${part.marks}');
    var columns = part.columns, type = part.type;
    final result = await showEditorDialog<bool>(context, (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(title: const Text('تعديل الفقرة'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: title, maxLines: null, decoration: const InputDecoration(labelText: 'التعليمات')),
        DropdownButtonFormField<String>(key: const ValueKey('part-type-dropdown'), value: type, isExpanded: true,
          decoration: const InputDecoration(labelText: 'نوع الفقرة'),
          items: [for (final e in partTypeNames.entries) DropdownMenuItem(value: e.key, child: Text('${e.value} (${e.key})'))],
          onChanged: (v) => update(() => type = v ?? type)),
        TextField(controller: marks, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الدرجات')),
        DropdownButtonFormField<int>(value: columns, isExpanded: true, decoration: const InputDecoration(labelText: 'عدد البنود في السطر'),
          items: const [DropdownMenuItem(value: 0, child: Text('تلقائي حسب نوع السؤال')),
            DropdownMenuItem(value: 1, child: Text('بند واحد')), DropdownMenuItem(value: 2, child: Text('بندان')),
            DropdownMenuItem(value: 3, child: Text('ثلاثة بنود'))],
          onChanged: (v) => update(() => columns = v ?? 0)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ'))])));
    if (result == true) {
      // Editing the wording of a part that already contains items asks first.
      var apply = true;
      if (part.items.isNotEmpty && title.text.trim() != part.label) {
        apply = await showEditorDialog<bool>(context, (ctx) => AlertDialog(
          title: const Text('تأكيد تعديل المنطوق'),
          content: Text('تحتوي هذه الفقرة على ${part.items.length} بند. تعديل المنطوق قد يؤثر على محتواها. هل تريد تعديل المنطوق؟'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('متابعة التعديل'))])) ?? false;
      }
      if (apply) {
        var proceed = true;
        if (type != part.type && part.items.isNotEmpty) {
          proceed = await showEditorDialog<bool>(context, (ctx) => AlertDialog(
            title: const Text('تغيير نوع الفقرة'),
            content: Text('تغيير النوع من «${partTypeNames[part.type]}» إلى «${partTypeNames[type]}» سيفرّغ بنود هذه الفقرة الحالية (${part.items.length} بند). هل تريد المتابعة؟'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تغيير النوع'))])) ?? false;
        }
        if (proceed) c.edit((paper) { paper.parts[index].label = title.text; paper.parts[index].marks = (int.tryParse(marks.text) ?? part.marks).clamp(0, 100).toInt(); paper.parts[index].columns = columns;
          if (type != part.type) { paper.parts[index].type = type; paper.parts[index].columns = 0; paper.parts[index].items = []; } });
      }
    }
    title.dispose(); marks.dispose();
  }

  Future<void> editItem(int partIndex, int itemIndex) async {
    final paper = c.current!;
    final old = itemIndex < 0 ? null : paper.parts[partIndex].items[itemIndex];
    final question = TextEditingController(text: old?.text ?? ''), answer = TextEditingController(text: old?.answer ?? '');
    final result = await showEditorDialog<bool>(context, (ctx) => AlertDialog(title: const Text('البند والإجابة'),
      content: SizedBox(width: 450, child: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: question, maxLines: 4, decoration: const InputDecoration(labelText: 'البند')),
        TextField(controller: answer, maxLines: 4, decoration: const InputDecoration(labelText: 'الإجابة'))])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ'))]));
    if (result == true && question.text.trim().isNotEmpty) {
      final item = old?.edit(text: question.text, answer: answer.text) ?? BankItem(id: 'manual-${DateTime.now().microsecondsSinceEpoch}',
        grade: paper.grade, type: paper.parts[partIndex].type, chapter: 0, page: 0, text: question.text, answer: answer.text, source: 'إضافة يدوية', sourceKind: 'custom');
      c.edit((value) { if (itemIndex < 0) { value.parts[partIndex].items.add(item); } else { value.parts[partIndex].items[itemIndex] = item; } });
    }
    question.dispose(); answer.dispose();
  }

  Future<void> chooseItem(int partIndex, int itemIndex) async {
    var query = '';
    final selected = await showDialog<BankItem>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
      final items = c.candidates(partIndex, itemIndex, query: query);
      return AlertDialog(title: const Text('اختيار من البنك'), content: SizedBox(width: 520, height: 450, child: Column(children: [
        TextField(decoration: const InputDecoration(labelText: 'بحث في البنود والإجابات'), onChanged: (v) => update(() => query = v)),
        Expanded(child: items.isEmpty ? const Center(child: Text('لا يوجد بديل مطابق في النطاق.')) : ListView.builder(itemCount: items.length,
          itemBuilder: (ctx, i) => ListTile(title: Text(items[i].text), subtitle: Text('${items[i].source} · صفحة PDF ${items[i].page}\n${items[i].answer}'),
            onTap: () => Navigator.pop(ctx, items[i])))),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))]);
    }));
    if (selected != null) c.edit((paper) { if (itemIndex < 0) { paper.parts[partIndex].items.add(selected); } else { paper.parts[partIndex].items[itemIndex] = selected; } });
  }

  Future<void> showBank(ExamPaper paper) async {
    var query = '';
    await showDialog<void>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
      final needle = ExamBank.normalized(query);
      final items = c.bank.eligible(paper).where((q) => ExamBank.normalized('${q.text} ${q.answer}').contains(needle)).toList();
      return AlertDialog(title: const Text('بنك الأسئلة'), content: SizedBox(width: 520, height: 450, child: Column(children: [
        TextField(decoration: const InputDecoration(labelText: 'بحث'), onChanged: (v) => update(() => query = v)),
        Expanded(child: ListView.builder(itemCount: items.length, itemBuilder: (ctx, i) => ListTile(title: Text(items[i].text),
          subtitle: Text('${items[i].source} · صفحة PDF ${items[i].page}\n${items[i].answer}'), onTap: () => openSource(ctx, items[i])))),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))]);
    }));
  }

  void _showPdfPreview(ExamPaper p) {
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => Scaffold(
      appBar: AppBar(title: const Text('معاينة PDF')),
      body: PdfPreview(
        build: (_) => ExamExports.pdf(p.copy(), answers: answers), initialPageFormat: PdfPageFormat.a4,
        canChangePageFormat: false, canChangeOrientation: false, canDebug: false, shouldRepaint: true,
        pdfFileName: 'chemistry-exam.pdf',
      ),
    )));
  }

  Widget _sheetIconButton(String tooltip, IconData icon, VoidCallback onPressed, {bool active = false}) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon),
    color: active ? const Color(0xff154c79) : null,
    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
    padding: EdgeInsets.zero,
    iconSize: 21,
  );

  // One narrow single row of icon-only controls: zoom out, the zoom readout
  // (tap resets to 100%), zoom in, fit width, fit page, PDF preview,
  // in-sheet editing, and the answers toggle.
  Widget _sheetToolbar(ExamPaper p) => Container(
    height: 44,
    color: Colors.white,
    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      _sheetIconButton('تصغير', Icons.zoom_out, () => _zoomBy(-0.1)),
      Tooltip(message: 'إعادة ضبط التكبير إلى 100٪', child: TextButton(
        onPressed: () => _setSheetZoom(1),
        style: TextButton.styleFrom(minimumSize: const Size(44, 36), padding: EdgeInsets.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        child: Text('${(_sheetZoom * 100).round()}%'))),
      _sheetIconButton('تكبير', Icons.zoom_in, () => _zoomBy(0.1)),
      _sheetIconButton('ملاءمة العرض', Icons.swap_horiz, _fitSheetWidth),
      _sheetIconButton('ملاءمة الورقة', Icons.fit_screen, _fitSheetPage),
      _sheetIconButton('معاينة PDF', Icons.description_outlined, () => _showPdfPreview(p)),
      _sheetIconButton('تحرير الورقة', _sheetEditMode ? Icons.edit : Icons.edit_outlined, () {
        final v = !_sheetEditMode;
        setState(() => _sheetEditMode = v);
        if (!v) unawaited(_commitSheetEdit());
      }, active: _sheetEditMode),
      _sheetIconButton('إظهار الأجوبة', answers ? Icons.visibility : Icons.visibility_off,
        () => setState(() => answers = !answers), active: answers),
    ]),
  );

  // Second narrow row (preview only): paper font and spacing tools. Tapping
  // a tool opens its control panel as a floating card under the strips;
  // sliders edit a draft while dragging and commit once on release.
  Widget _sheetToolsToolbar() => Container(
    height: 42,
    color: Colors.white,
    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      _sheetIconButton('خط الورقة', Icons.text_fields, () => _toggleTool('font'), active: _openTool == 'font'),
      _sheetIconButton('المسافة بين الأسطر', Icons.format_line_spacing, () => _toggleTool('line'), active: _openTool == 'line'),
      _sheetIconButton('تباعد الأسئلة', Icons.view_agenda, () => _toggleTool('question'), active: _openTool == 'question'),
      _sheetIconButton('المسافة بين البنود', Icons.view_column, () => _toggleTool('column'), active: _openTool == 'column'),
    ]),
  );

  void _toggleTool(String tool) => setState(() => _openTool = _openTool == tool ? null : tool);

  void _commitToolSlider() {
    final fontSize = _draftFontSize, lineGap = _draftLineGap,
      questionSpacing = _draftQuestionSpacing, columnSpacing = _draftColumnSpacing;
    _draftFontSize = _draftLineGap = _draftQuestionSpacing = _draftColumnSpacing = null;
    if (fontSize == null && lineGap == null && questionSpacing == null && columnSpacing == null) return;
    c.edit((p) {
      if (fontSize != null) p.fontSize = fontSize;
      if (lineGap != null) p.lineSpacing = 1 + lineGap / p.fontSize;
      if (questionSpacing != null) p.questionSpacing = questionSpacing;
      if (columnSpacing != null) p.columnSpacing = columnSpacing;
    });
  }

  Widget _sheetToolPanel(ExamPaper p) {
    final (String title, Widget body) = switch (_openTool) {
      'font' => ('خط الورقة', _toolFontBody(p)),
      'line' => ('المسافة الإضافية بين الأسطر', _toolLineBody(p)),
      'question' => ('تباعد الأسئلة', _toolQuestionBody(p)),
      _ => ('المسافة بين البنود', _toolColumnSpacingBody(p)),
    };
    return Card(
      elevation: 6,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 2, 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            const Spacer(),
            IconButton(icon: const Icon(Icons.close, size: 18), tooltip: 'إغلاق',
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36), padding: EdgeInsets.zero,
              onPressed: () => setState(() => _openTool = null)),
          ]),
          body,
        ]),
      ),
    );
  }

  Widget _toolFontBody(ExamPaper p) => Column(mainAxisSize: MainAxisSize.min, children: [
    Row(children: [
      ChoiceChip(key: const ValueKey('tool-font-cairo'), label: const Text('Cairo'),
        selected: p.font == 'Cairo', onSelected: (_) => c.edit((paper) => paper.font = 'Cairo')),
      const SizedBox(width: 8),
      ChoiceChip(key: const ValueKey('tool-font-amiri'), label: const Text('Amiri'),
        selected: p.font == 'Amiri', onSelected: (_) => c.edit((paper) => paper.font = 'Amiri')),
    ]),
    Row(children: [
      const Text('حجم الخط'),
      Expanded(child: Slider(
        key: const ValueKey('tool-font-size-slider'),
        value: (_draftFontSize ?? p.fontSize).clamp(10, 22).toDouble(), min: 10, max: 22, divisions: 12,
        onChanged: (v) => setState(() => _draftFontSize = v),
        onChangeEnd: (_) => _commitToolSlider())),
      SizedBox(width: 32, child: Text((_draftFontSize ?? p.fontSize).toStringAsFixed(0), textAlign: TextAlign.end)),
    ]),
  ]);

  Widget _toolLineBody(ExamPaper p) {
    final value = _draftLineGap ?? (((p.lineSpacing - 1) * p.fontSize).clamp(0, 15).toDouble());
    return Row(children: [
      Expanded(child: Slider(
        key: const ValueKey('tool-line-spacing-slider'),
        value: value, min: 0, max: 15, divisions: 60,
        onChanged: (v) => setState(() => _draftLineGap = v),
        onChangeEnd: (_) => _commitToolSlider())),
      SizedBox(width: 44, child: Text(value.toStringAsFixed(2), textAlign: TextAlign.end)),
    ]);
  }

  Widget _toolQuestionBody(ExamPaper p) {
    final value = _draftQuestionSpacing ?? p.questionSpacing.clamp(0, 24).toDouble();
    return Row(children: [
      Expanded(child: Slider(
        key: const ValueKey('tool-question-spacing-slider'),
        value: value, min: 0, max: 24, divisions: 24,
        onChanged: (v) => setState(() => _draftQuestionSpacing = v),
        onChangeEnd: (_) => _commitToolSlider())),
      SizedBox(width: 36, child: Text(value.toStringAsFixed(0), textAlign: TextAlign.end)),
    ]);
  }

  Widget _toolColumnSpacingBody(ExamPaper p) {
    final value = _draftColumnSpacing ?? p.columnSpacing.clamp(0, 24).toDouble();
    return Row(children: [
      Expanded(child: Slider(
        key: const ValueKey('tool-column-spacing-slider'),
        value: value, min: 0, max: 24, divisions: 24,
        onChanged: (v) => setState(() => _draftColumnSpacing = v),
        onChangeEnd: (_) => _commitToolSlider())),
      SizedBox(width: 36, child: Text(value.toStringAsFixed(0), textAlign: TextAlign.end)),
    ]);
  }

  Widget preview(ExamPaper p) => Column(children: [
    _sheetToolbar(p),
    _sheetToolsToolbar(),
    if (p.stale) const Padding(padding: EdgeInsets.only(top: 4, bottom: 6), child: Text('النطاق تغيّر منذ آخر توليد؛ راجع الورقة قبل التصدير.', style: TextStyle(color: Colors.deepOrange))),
    Expanded(child: Stack(children: [
      LayoutBuilder(builder: (context, constraints) {
        _sheetViewport = Size(constraints.maxWidth, constraints.maxHeight);
        if (!_zoomInitialized && constraints.maxWidth.isFinite && constraints.maxWidth > 0) {
          _zoomInitialized = true;
          WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _fitSheetWidth(); });
        }
        return InteractiveViewer(
          constrained: false,
          transformationController: _sheetTx,
          minScale: 0.1,
          maxScale: 4,
          boundaryMargin: const EdgeInsets.all(300),
          child: Align(alignment: Alignment.topCenter, child: _sheet(p)),
        );
      }),
      if (_openTool != null)
        Positioned(top: 6, left: 8, right: 8, child: _sheetToolPanel(p)),
    ])),
  ]);

  // --- True A4 sheet preview -------------------------------------------------
  // Every page is a fixed 794x1123 sheet (A4 at 96dpi). The paper's blocks
  // (header, note, part labels, item rows, closing rules, footer — the same
  // block granularity the PDF exporter uses) are measured with TextPainter
  // at the exact styles/widths they are rendered with, then packed greedily
  // into pages. Questions-only sheets shrink uniformly to fit one page
  // (down to the shared 7pt floor), exactly like the PDF; with answers the
  // configured size is kept and the content flows over as many pages as it
  // needs. Pages are cached by content so pinch-zoom frames never re-measure.
  static const double _pagePadH = 52;
  static const double _pagePadV = 44;
  double get _contentWidth => _pageWidth - 2 * _pagePadH;
  double get _contentHeight => _pageHeight - 2 * _pagePadV;

  Widget _sheet(ExamPaper p) {
    final sig = '${jsonEncode(p.toJson())}|$answers|$_sheetEditMode|$_editingKey|$_sheetFontsReady';
    if (_pagesSig != sig || _pagesCache == null) {
      _pagesSig = sig;
      _pagesCache = _buildSheetPages(p);
    }
    final pages = _pagesCache!;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < pages.length; i++)
        Container(
          key: i == 0 ? _sheetKey : null,
          width: _pageWidth,
          height: _pageHeight,
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: Colors.white,
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 2))]),
          padding: const EdgeInsets.symmetric(horizontal: _pagePadH, vertical: _pagePadV),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: pages[i]),
        ),
    ]);
  }

  List<List<Widget>> _buildSheetPages(ExamPaper p) {
    final cap = _contentHeight - 24; // safety slack inside the page padding
    double total(List<({double h, Widget w})> bs) => bs.fold(0.0, (a, b) => a + b.h);
    var blocks = _sheetBlocks(p, 1);
    if (!answers && total(blocks) > cap) {
      final floor = (7.0 / p.fontSize).clamp(0.05, 1.0).toDouble();
      final floorBlocks = _sheetBlocks(p, floor);
      if (total(floorBlocks) > cap) {
        blocks = floorBlocks;
      } else {
        var low = floor, high = 1.0;
        for (var i = 0; i < 7; i++) {
          final mid = (low + high) / 2;
          if (total(_sheetBlocks(p, mid)) <= cap) { low = mid; } else { high = mid; }
        }
        blocks = _sheetBlocks(p, low);
      }
    }
    final pages = <List<Widget>>[<Widget>[]];
    var used = 0.0;
    for (final b in blocks) {
      if (used > 0 && used + b.h > cap) { pages.add(<Widget>[]); used = 0; }
      pages.last.add(b.w);
      used += b.h;
    }
    return pages;
  }

  List<({double h, Widget w})> _sheetBlocks(ExamPaper p, double scale) {
    final fs = p.fontSize * scale;
    final base = TextStyle(fontFamily: p.font, fontSize: fs,
      height: p.lineSpacing.clamp(0.8, 2.6).toDouble(), color: Colors.black);
    final bold = base.copyWith(fontWeight: FontWeight.bold);
    final small = base.copyWith(fontSize: ((p.fontSize - 1) * scale).clamp(6.0, 40.0).toDouble());
    final shortageStyle = base.copyWith(fontSize: (fs - 2 * scale).clamp(6.0, 40.0).toDouble(), color: Colors.red[800]);
    final colGap = p.columnSpacing.clamp(0, 24).toDouble() * scale;
    final qGap = p.questionSpacing.clamp(0, 24).toDouble() * scale;
    final cw = _contentWidth;
    // In edit mode every editable text gains a border and padding (see
    // _sheetText); account for it so measured and rendered heights agree.
    final pad = _sheetEditMode ? 6.0 : 0.0;
    double th(String s, TextStyle st, double w) {
      final tp = TextPainter(text: TextSpan(text: s, style: st), textDirection: TextDirection.rtl)
        ..layout(maxWidth: w);
      return tp.height;
    }
    double tw(String s, TextStyle st) {
      final tp = TextPainter(text: TextSpan(text: s, style: st), textDirection: TextDirection.rtl)
        ..layout(maxWidth: double.infinity);
      return tp.width;
    }
    double maxOf(List<double> vs) => vs.reduce((a, b) => a > b ? a : b);
    final out = <({double h, Widget w})>[];
    void add(double h, Widget w) => out.add((h: h + 1, w: w));

    // Header: school | title block | grade/subject/duration.
    final third = cw / 4, half = cw / 2;
    final headerH = maxOf([
      th(p.school, bold, third) + pad,
      th(p.title, bold, half) + pad
        + maxOf([th('للعام الدراسي ', bold, half), th(p.year, bold, (half - tw('للعام الدراسي ', bold)).clamp(20.0, half).toDouble())]) + pad
        + th('الدور الأول', bold, half),
      th('الصف: ${gradeNames[p.grade]}', bold, third) + th('المادة: الكيمياء', bold, third)
        + maxOf([th('الوقت: ', bold, third), th(p.duration, bold, (third - tw('الوقت: ', bold)).clamp(20.0, third).toDouble())]) + pad,
    ]);
    add(headerH, Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: _sheetText('school', p.school, bold)),
      Expanded(flex: 2, child: Column(children: [
        _sheetText('title', p.title, bold, align: TextAlign.center),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('للعام الدراسي ', style: bold),
          Flexible(child: _sheetText('year', p.year, bold, align: TextAlign.center)),
        ]),
        Text('الدور الأول', style: bold, textAlign: TextAlign.center),
      ])),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('الصف: ${gradeNames[p.grade]}', style: bold),
        Text('المادة: الكيمياء', style: bold),
        Row(children: [
          Text('الوقت: ', style: bold),
          Flexible(child: _sheetText('duration', p.duration, bold)),
        ]),
      ])),
    ]));
    add(14, const Divider(height: 14, thickness: 1.4, color: Colors.black87));
    final noteH = 8 * scale
      + maxOf([th('ملاحظة: ', bold, cw), th(p.note, bold, (cw - tw('ملاحظة: ', bold)).clamp(20.0, cw).toDouble())]) + pad;
    add(noteH, Padding(padding: EdgeInsets.symmetric(vertical: 4 * scale), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Text('ملاحظة: ', style: bold),
      Flexible(child: _sheetText('note', p.note, bold, align: TextAlign.center)),
    ])));

    Widget cell(int i, int j) {
      final item = p.parts[i].items[j];
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${j + 1}- ', style: base),
          Expanded(child: _sheetText('itemText:$i:$j', item.text, base)),
        ]),
        if (answers) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('الإجابة: ', style: small),
          Expanded(child: _sheetText('itemAnswer:$i:$j', item.answer, small)),
        ]),
      ]);
    }

    final qEnds = questionEndFlags(p.parts);
    for (var i = 0; i < p.parts.length; i += 2) {
      for (var k = i; k < i + 2 && k < p.parts.length; k++) {
        final part = p.parts[k];
        final columns = part.layoutColumns;
        final marksW = _sheetEditMode
          ? tw('(', bold) + 56 + tw(' درجات)', bold)
          : tw('(', bold) + tw('${part.marks}', bold) + tw(' درجات)', bold);
        final labelW = (cw - 12 * scale - marksW).clamp(40.0, cw).toDouble();
        add(th(part.label, bold, labelW) + 2 * pad + 2 * scale,
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _sheetText('label:$k', part.label, bold)),
              SizedBox(width: 12 * scale),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text('(', style: bold),
                _sheetText('marks:$k', '${part.marks}', bold, fieldWidth: 56, keyboardType: TextInputType.number),
                Text(' درجات)', style: bold),
              ]),
            ]),
            SizedBox(height: 2 * scale),
          ]));
        final cellW = (cw - colGap * (columns - 1)) / columns;
        for (var first = 0; first < part.items.length; first += columns) {
          var rowH = 0.0;
          final cells = <Widget>[];
          for (var col = 0; col < columns; col++) {
            final j = first + col;
            if (j >= part.items.length) { cells.add(const Expanded(child: SizedBox())); continue; }
            final item = part.items[j];
            var cellH = th(item.text, base, (cellW - tw('${j + 1}- ', base)).clamp(20.0, cellW).toDouble()) + pad;
            if (answers) {
              cellH += th(item.answer, small, (cellW - tw('الإجابة: ', small)).clamp(20.0, cellW).toDouble()) + pad;
            }
            if (cellH > rowH) rowH = cellH;
            cells.add(Expanded(child: cell(k, j)));
          }
          add(rowH, Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var c = 0; c < cells.length; c++) ...[
              cells[c],
              if (c < cells.length - 1) SizedBox(width: colGap),
            ],
          ]));
        }
        if (part.items.length < part.count) {
          final shortageText = '[تنبيه: البنود المتاحة ${part.items.length} من ${part.count}]';
          add(th(shortageText, shortageStyle, cw), Text(shortageText, style: shortageStyle));
        }
        // All parts of a question share one closing rule, as in the PDF.
        if (qEnds[k]) add(1 + qGap, Container(height: 1, margin: EdgeInsets.only(bottom: qGap), color: Colors.black));
      }
    }
    add(6 * scale, SizedBox(height: 6 * scale));
    add(th(p.footer1, bold, cw) + th(p.footer2, bold, cw) + 2 * pad,
      Column(children: [
        _sheetText('footer1', p.footer1, bold, align: TextAlign.center),
        _sheetText('footer2', p.footer2, bold, align: TextAlign.center),
      ]));
    if (p.teacherRight.isNotEmpty || p.teacherLeft.isNotEmpty) {
      add(maxOf([th(p.teacherRight, bold, cw / 2), th(p.teacherLeft, bold, cw / 2)]) + 2 * pad,
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _sheetText('teacherRight', p.teacherRight, bold)),
          Expanded(child: _sheetText('teacherLeft', p.teacherLeft, bold, align: TextAlign.left)),
        ]));
    }
    return out;
  }

  Widget _sheetText(String key, String value, TextStyle style, {TextAlign align = TextAlign.start, double? fieldWidth, TextInputType? keyboardType}) {
    if (!_sheetEditMode) return Text(value, style: style, textAlign: align);
    if (_editingKey == key) {
      final field = TextField(
        key: ValueKey('sheet-edit-field-$key'),
        controller: _editController,
        autofocus: true,
        maxLines: null,
        keyboardType: keyboardType,
        style: style,
        textAlign: align,
        decoration: const InputDecoration(isDense: true, filled: true, fillColor: Color(0xfffffbe6),
          contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 4), border: OutlineInputBorder()),
        onSubmitted: (_) => _commitSheetEdit(),
        onTapOutside: (_) => _commitSheetEdit(),
      );
      return fieldWidth == null ? field : SizedBox(width: fieldWidth, child: field);
    }
    return InkWell(
      onTap: () => _startSheetEdit(key, value),
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: const Color(0xff154c79).withOpacity(0.35)), borderRadius: BorderRadius.circular(4)),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Text(value, style: style, textAlign: align),
      ),
    );
  }

  Future<void> _startSheetEdit(String key, String value) async {
    if (_editingKey != null && _editingKey != key) await _commitSheetEdit();
    if (!mounted) return;
    setState(() {
      _editingKey = key;
      _editController?.dispose();
      _editController = TextEditingController(text: value);
    });
  }

  Future<void> _commitSheetEdit() async {
    final key = _editingKey;
    final ctrl = _editController;
    if (key == null || ctrl == null) return;
    final value = ctrl.text;
    _editingKey = null;
    _editController = null;
    ctrl.dispose();
    if (mounted) setState(() {});
    await _applySheetEdit(key, value);
  }

  String _sheetCurrentValue(String key) {
    final p = c.current;
    if (p == null) return '';
    final seg = key.split(':');
    switch (seg[0]) {
      case 'label': return p.parts[int.parse(seg[1])].label;
      case 'marks': return '${p.parts[int.parse(seg[1])].marks}';
      case 'itemText': return p.parts[int.parse(seg[1])].items[int.parse(seg[2])].text;
      case 'itemAnswer': return p.parts[int.parse(seg[1])].items[int.parse(seg[2])].answer;
      case 'school': return p.school;
      case 'title': return p.title;
      case 'year': return p.year;
      case 'duration': return p.duration;
      case 'note': return p.note;
      case 'footer1': return p.footer1;
      case 'footer2': return p.footer2;
      case 'teacherRight': return p.teacherRight;
      case 'teacherLeft': return p.teacherLeft;
      default: return '';
    }
  }

  Future<void> _applySheetEdit(String key, String value, {bool askConfirm = true}) async {
    final paper = c.current;
    if (paper == null) return;
    if (_sheetCurrentValue(key) == value) return;
    final seg = key.split(':');
    if (seg[0] == 'label') {
      final i = int.parse(seg[1]);
      final part = paper.parts[i];
      if (askConfirm && mounted && part.items.isNotEmpty) {
        final ok = await showEditorDialog<bool>(context, (ctx) => AlertDialog(
          title: const Text('تأكيد تعديل المنطوق'),
          content: Text('تحتوي هذه الفقرة على ${part.items.length} بند. تعديل المنطوق قد يؤثر على محتواها. هل تريد تعديل المنطوق؟'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('متابعة التعديل'))])) ?? false;
        if (!ok) return;
      }
      c.edit((p) => p.parts[i].label = value);
    } else if (seg[0] == 'marks') {
      final i = int.parse(seg[1]);
      final marks = (int.tryParse(value.trim()) ?? paper.parts[i].marks).clamp(0, 100).toInt();
      c.edit((p) => p.parts[i].marks = marks);
    } else if (seg[0] == 'itemText') {
      final i = int.parse(seg[1]), j = int.parse(seg[2]);
      c.edit((p) => p.parts[i].items[j] = p.parts[i].items[j].edit(text: value));
    } else if (seg[0] == 'itemAnswer') {
      final i = int.parse(seg[1]), j = int.parse(seg[2]);
      c.edit((p) => p.parts[i].items[j] = p.parts[i].items[j].edit(answer: value));
    } else {
      c.edit((p) {
        switch (key) {
          case 'school': p.school = value; break;
          case 'title': p.title = value; break;
          case 'year': p.year = value; break;
          case 'duration': p.duration = value; break;
          case 'note': p.note = value; break;
          case 'footer1': p.footer1 = value; break;
          case 'footer2': p.footer2 = value; break;
          case 'teacherRight': p.teacherRight = value; break;
          case 'teacherLeft': p.teacherLeft = value; break;
        }
      });
    }
  }
}

Future<void> openSource(BuildContext context, BankItem item) async {
  if (item.page <= 0 || item.sourceKind == 'custom') {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('هذا بند يدوي بلا صفحة مصدر.')));
    return;
  }
  final isHandout = item.sourceKind == 'handout';
  final String path;
  final int page;
  if (!isHandout) {
    path = item.grade == 1 ? 'كتاب الكيمياء اول متوسط.pdf' : 'كتاب الكيمياء الثاني المتوسط.pdf';
    page = item.page - 1;
  } else if (item.grade == 1) {
    path = 'الكيمياء_حسين_حمزة_الاول_المتوسط_2027_cleaned.pdf';
    page = item.page - 1;
  } else {
    path = 'assets/handout-g2-excerpts.pdf';
    final raw = await rootBundle.loadString('assets/content/handout-g2-excerpt-map.json');
    final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    final mapped = map['${item.page}'];
    if (mapped is! num) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('صفحة الملزمة غير موجودة في المقتطف المرفق؛ جدّد المقتطف عبر tools/prepare_handout.py.')));
      return;
    }
    page = mapped.toInt();
  }
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => Scaffold(
    appBar: AppBar(title: Text('${item.source} · صفحة PDF ${item.page}')),
    body: Column(children: [
      if (isHandout && item.grade == 2) const Padding(padding: EdgeInsets.all(8), child: Text('الصفحة من مقتطف الملزمة المرفق، ورقمها هو رقم الصفحة في الملف الأصلي.')),
      Expanded(child: PdfPreview(build: (_) async { final data = await rootBundle.load(path); return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes); },
        pages: [page], useActions: false, canChangePageFormat: false, canChangeOrientation: false, canDebug: false)),
    ]),
  )));
}
