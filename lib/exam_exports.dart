import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import 'data/stored_zip_writer.dart';
import 'exam_model.dart';

class ExamExports {
  static Future<Uint8List> pdf(ExamPaper paper, {bool answers = false}) async {
    final family = paper.font == 'Amiri' ? 'Amiri' : 'Cairo';
    final regular = pw.Font.ttf(await rootBundle.load('assets/$family-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/$family-Bold.ttf'));
    final symbols = pw.Font.ttf(await rootBundle.load('assets/DejaVuSans.ttf'));
    final theme = pw.ThemeData.withFont(base: regular, bold: bold, fontFallback: [symbols]);
    final doc = pw.Document(theme: theme);
    const pageFormat = PdfPageFormat.a4;
    const margin = pw.EdgeInsets.symmetric(horizontal: 38, vertical: 35);
    final contentWidth = pageFormat.width - margin.horizontal;
    pw.Text text(String value, {bool strong = false, double? size, double scale = 1, pw.TextAlign align = pw.TextAlign.right}) => pw.Text(
      value, textDirection: pw.TextDirection.rtl, textAlign: align,
      style: pw.TextStyle(
        font: strong ? bold : regular,
        fontSize: (size ?? paper.fontSize) * scale,
        lineSpacing: (paper.lineSpacing - 1).clamp(0, 1) * paper.fontSize * scale));
    // The sheet is laid out at its FULL width — the type wraps edge to edge, so
    // no side gap is ever left — and any fitting shrinks the type and the gaps
    // by ONE uniform scale, keeping the proportions intact (no distortion).
    // This mirrors the web exporter's examFitOnePage rule.
    List<pw.Widget> blocks(double scale) {
      final gap = paper.columnSpacing.clamp(0, 24).toDouble() * scale;
      final questionGap = paper.questionSpacing.clamp(0, 24).toDouble() * scale;
      void addPart(List<pw.Widget> out, ExamPart p) {
        final columns = p.layoutColumns;
        pw.Widget itemCell(int index) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            text('${index + 1}- ${p.items[index].text}', scale: scale),
            if (answers) text('الإجابة: ${p.items[index].answer}', size: paper.fontSize - 1, scale: scale),
          ],
        );
        out.add(pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('(${p.marks} درجات)', style: pw.TextStyle(font: bold, fontSize: paper.fontSize * scale), textDirection: pw.TextDirection.rtl),
          pw.SizedBox(width: 12 * scale), pw.Expanded(child: text(p.label, strong: true, scale: scale)),
        ]));
        for (var first = 0; first < p.items.length; first += columns) {
          out.add(pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            // PDF rows are LTR, so reverse the cells to place item 1 at the right.
            for (var column = columns - 1; column >= 0; column--) ...[
              pw.Expanded(child: first + column < p.items.length ? itemCell(first + column) : pw.SizedBox()),
              if (column > 0) pw.SizedBox(width: gap),
            ],
          ]));
        }
        if (p.items.length < p.count) {
          out.add(text('[تنبيه: البنود المتاحة ${p.items.length} من ${p.count}]', size: paper.fontSize - 2, scale: scale));
        }
      }
      final out = <pw.Widget>[
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: text('الصف: ${gradeNames[paper.grade]}\nالمادة: الكيمياء\nالوقت: ${paper.duration}', strong: true, scale: scale)),
          pw.Expanded(flex: 2, child: text('${paper.title}\nللعام الدراسي ${paper.year}\nالدور الأول', strong: true, align: pw.TextAlign.center, scale: scale)),
          pw.Expanded(child: text(paper.school, strong: true, scale: scale)),
        ]),
        pw.Divider(thickness: 1.4),
        pw.Padding(padding: pw.EdgeInsets.symmetric(vertical: 4 * scale), child: text('ملاحظة: ${paper.note}', strong: true, align: pw.TextAlign.center, scale: scale)),
      ];
      final qEnds = questionEndFlags(paper.parts);
      for (var i = 0; i < paper.parts.length; i++) {
        // All parts of a question share one closing rule, as in the source sheet.
        addPart(out, paper.parts[i]);
        if (qEnds[i]) out.add(pw.Container(height: 1, margin: pw.EdgeInsets.only(bottom: questionGap), color: PdfColors.black));
      }
      out.add(pw.SizedBox(height: 6 * scale));
      out.add(text('${paper.footer1}\n${paper.footer2}', strong: true, align: pw.TextAlign.center, scale: scale));
      if (paper.teacherRight.isNotEmpty || paper.teacherLeft.isNotEmpty) {
        out.add(pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: text(paper.teacherRight, strong: true, scale: scale)),
          pw.Expanded(child: text(paper.teacherLeft, strong: true, align: pw.TextAlign.left, scale: scale)),
        ]));
      }
      return out;
    }
    // dart_pdf can only break BETWEEN blocks, so a block taller than the sheet
    // would stall the flow forever. Every block is therefore capped at the
    // sheet's content height: ordinary blocks are untouched (scale 1) and an
    // over-long one shrinks uniformly inside its own block — never distorted
    // and never able to break pagination.
    final maxBlockHeight = pageFormat.height - margin.vertical - 1;
    pw.Widget guarded(pw.Widget block) => pw.Container(
      constraints: pw.BoxConstraints(maxHeight: maxBlockHeight),
      child: pw.FittedBox(
        fit: pw.BoxFit.scaleDown,
        alignment: pw.Alignment.topCenter,
        child: pw.SizedBox(width: contentWidth, child: block),
      ),
    );
    // A spanning Column inside MultiPage paginates exactly, so the very same
    // layout measures the fit and renders the final document.
    pw.Page sheet(double scale) => pw.MultiPage(
      pageFormat: pageFormat,
      margin: margin,
      maxPages: 100,
      build: (_) => [
        pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [for (final block in blocks(scale)) guarded(block)],
        ),
      ],
    );
    Future<int> pageCount(double scale) async {
      final probe = pw.Document(theme: theme);
      probe.addPage(sheet(scale));
      final bytes = await probe.save();
      return RegExp(r'/Type\s*/Page\b').allMatches(ascii.decode(bytes, allowInvalid: true)).length;
    }
    var scale = 1.0;
    // Questions-only sheets must land on ONE A4 page: probe the real layout and
    // lower the uniform scale until the paper fits. With answers the paper is
    // never forced («دون اجبار») — the configured size is kept and the content
    // flows onto as many sheets as it needs, answer under each item.
    if (!answers && await pageCount(1) > 1) {
      // 7pt is the readability floor shared with the Word and web exporters:
      // a paper that still overflows keeps a readable size and flows to a next
      // sheet instead of being distorted below it.
      final floor = (7.0 / paper.fontSize).clamp(0.05, 1.0);
      if (await pageCount(floor) > 1) {
        scale = floor;
      } else {
        var low = floor, high = 1.0;
        for (var i = 0; i < 7; i++) {
          final mid = (low + high) / 2;
          if (await pageCount(mid) == 1) { low = mid; } else { high = mid; }
        }
        scale = low;
      }
    }
    doc.addPage(sheet(scale));
    return doc.save();
  }

  static Uint8List docx(ExamPaper paper, {bool answers = false}) {
    String x(String s) => const HtmlEscape(HtmlEscapeMode.element).convert(s);
    final font = paper.font == 'Amiri' ? 'Amiri' : 'Cairo';
    // Formulae have their own LTR runs so Word does not reverse parentheses.
    final formula = RegExp(r'(?:pH|(?:[0-9]+)?(?:[A-Z][a-z]?|\([A-Z][A-Za-z]*\))[₀-₉0-9⁺⁻]*(?:(?:[A-Z][a-z]?|\([A-Z][A-Za-z]*\))[₀-₉0-9⁺⁻]*)*)(?:\s*(?:\+|→|⇌|=)\s*(?:[0-9]+)?(?:[A-Z][a-z]?|\([A-Z][A-Za-z]*\))[₀-₉0-9⁺⁻]*(?:(?:[A-Z][a-z]?|\([A-Z][A-Za-z]*\))[₀-₉0-9⁺⁻]*)*)*');
    // Single-sheet rule for the questions sheet in Word too: estimate the
    // printed height and shrink the font (spacing attributes stay untouched)
    // until the paper fits one A4 page. 1pt = 20 twips; Arabic text averages
    // ~0.52em per character. The answers edition is never forced onto one page
    // («دون اجبار»): it keeps the configured font and flows onto extra sheets.
    var fittedSize = paper.fontSize;
    if (!answers) {
      const avail = 16838 - 1400; // A4 height minus 700-twip top/bottom margins
      final fs = paper.fontSize;
      final lineTwips = 24 * fs * paper.lineSpacing.clamp(1, 2.6).toDouble();
      var est = 0.0;
      int wrap(double widthTwips, String value) {
        final cpl = (widthTwips / (0.52 * fs * 20)).floor().clamp(14, 400);
        return (value.length / cpl).ceil().clamp(1, 50);
      }
      void countPara(String value, double widthTwips, double afterTwips) {
        est += wrap(widthTwips, value) * lineTwips + afterTwips;
      }
      countPara(paper.school, 10386, 0);
      countPara(paper.title, 10386, 0);
      countPara('الصف: ${gradeNames[paper.grade]}     المادة: الكيمياء     الوقت: ${paper.duration}', 10386, 0);
      countPara('للعام الدراسي ${paper.year}     الدور الأول', 10386, 0);
      countPara('ملاحظة: ${paper.note}', 10386, 0);
      final qEnds = questionEndFlags(paper.parts);
      for (var i = 0; i < paper.parts.length; i += 2) {
        for (var partIndex = i; partIndex < i + 2 && partIndex < paper.parts.length; partIndex++) {
          final part = paper.parts[partIndex];
          final columns = part.layoutColumns;
          final endQuestion = qEnds[partIndex];
          final hasShortage = part.items.length < part.count;
          countPara('${part.label} (${part.marks} درجات)', 10386, 0);
          if (part.items.isNotEmpty) {
            final cellWidth = 10386 ~/ columns;
            for (var first = 0; first < part.items.length; first += columns) {
              for (var col = 0; col < columns; col++) {
                final index = first + col;
                final lastRow = first + columns >= part.items.length;
                final addSpacing = endQuestion && !hasShortage && lastRow;
                final afterTwips = (addSpacing && !answers) ? paper.questionSpacing * 20.0 : 0.0;
                if (index < part.items.length) {
                  countPara('${index + 1}- ${part.items[index].text}', cellWidth.toDouble(), afterTwips);
                  if (answers) countPara('الإجابة: ${part.items[index].answer}', cellWidth.toDouble(), addSpacing ? paper.questionSpacing * 20.0 : 0.0);
                } else {
                  est += lineTwips + (addSpacing ? paper.questionSpacing * 20.0 : 0.0);
                }
              }
            }
          }
          if (hasShortage) countPara('[تنبيه: البنود المتاحة ${part.items.length} من ${part.count}]', 10386, endQuestion ? paper.questionSpacing * 20.0 : 0.0);
        }
      }
      countPara(paper.footer1, 10386, 0);
      countPara(paper.footer2, 10386, 0);
      if (paper.teacherRight.isNotEmpty || paper.teacherLeft.isNotEmpty) {
        countPara(paper.teacherRight.isNotEmpty ? paper.teacherRight : paper.teacherLeft, 5193, 0);
      }
      if (est > avail * 0.96) {
        // The sheet rule never shrinks below 7pt, matching the web exporter
        // (examDocxFitFontSize) and keeping the printout readable.
        fittedSize = (fs * avail * 0.96 / est).clamp(7.0, fs).toDouble();
      }
    }
    String run(String value, bool ltr, bool bold) => '<w:r><w:rPr>${ltr ? '<w:rtl w:val="0"/>' : '<w:rtl/>'}'
      '<w:rFonts w:ascii="$font" w:hAnsi="$font" w:cs="$font"/>'
      '${bold ? '<w:b/><w:bCs/>' : ''}<w:sz w:val="${(fittedSize * 2).round()}"/>'
      '<w:szCs w:val="${(fittedSize * 2).round()}"/></w:rPr><w:t xml:space="preserve">${x(value)}</w:t></w:r>';
    String runs(String value, bool bold) {
      final result = <String>[]; var at = 0;
      for (final match in formula.allMatches(value)) {
        if (match.start > at) result.add(run(value.substring(at, match.start), false, bold));
        result.add(run(match.group(0)!, true, bold)); at = match.end;
      }
      if (at < value.length) result.add(run(value.substring(at), false, bold));
      return result.join();
    }
    String para(String s, {bool bold = false, bool keep = false, bool endQuestion = false, bool center = false}) => '<w:p><w:pPr><w:bidi/><w:jc w:val="${center ? 'center' : 'right'}"/>'
      '<w:spacing w:before="0" w:after="${endQuestion ? (paper.questionSpacing * 20).round() : 0}" '
      'w:line="${(paper.lineSpacing.clamp(1, 2.6) * 240).round()}" w:lineRule="auto"/>'
      '${keep ? '<w:keepNext/>' : ''}<w:keepLines/></w:pPr>${runs(s, bold)}</w:p>';
    final body = <String>[
      para(paper.school, bold: true), para(paper.title, bold: true),
      para('الصف: ${gradeNames[paper.grade]}     المادة: الكيمياء     الوقت: ${paper.duration}'),
      para('للعام الدراسي ${paper.year}     الدور الأول'), para('ملاحظة: ${paper.note}', bold: true, center: true),
    ];
    // Fixed-width RTL tables retain the same column order in Word and PDF.
    final qEnds = questionEndFlags(paper.parts);
    for (var i = 0; i < paper.parts.length; i += 2) {
      for (var partIndex = i; partIndex < i + 2 && partIndex < paper.parts.length; partIndex++) {
        final part = paper.parts[partIndex];
        final columns = part.layoutColumns;
        final endQuestion = qEnds[partIndex];
        final hasShortage = part.items.length < part.count;
        body.add(para('${part.label} (${part.marks} درجات)', bold: true, keep: part.items.isNotEmpty || hasShortage));
        if (part.items.isNotEmpty) {
          final cellWidth = 10386 ~/ columns;
          final gap = (paper.columnSpacing.clamp(0, 24) * 10).round();
          final rows = <String>[];
          for (var first = 0; first < part.items.length; first += columns) {
            final cells = <String>[];
            for (var col = 0; col < columns; col++) {
              final index = first + col;
              final lastRow = first + columns >= part.items.length;
              final addSpacing = endQuestion && !hasShortage && lastRow;
              final content = index < part.items.length
                ? para('${index + 1}- ${part.items[index].text}', endQuestion: addSpacing && !answers)
                  + (answers ? para('الإجابة: ${part.items[index].answer}', endQuestion: addSpacing) : '')
                : para('', endQuestion: addSpacing);
              cells.add('<w:tc><w:tcPr><w:tcW w:w="$cellWidth" w:type="dxa"/></w:tcPr>$content</w:tc>');
            }
            rows.add('<w:tr>${cells.join()}</w:tr>');
          }
          body.add('<w:tbl><w:tblPr><w:bidiVisual/><w:tblW w:w="10386" w:type="dxa"/>'
            '<w:tblLayout w:type="fixed"/><w:tblCellMar><w:left w:w="$gap" w:type="dxa"/>'
            '<w:right w:w="$gap" w:type="dxa"/></w:tblCellMar></w:tblPr>'
            '<w:tblGrid>${List.filled(columns, '<w:gridCol w:w="$cellWidth"/>').join()}</w:tblGrid>${rows.join()}</w:tbl>');
        }
        if (hasShortage) {
          body.add(para('[تنبيه: البنود المتاحة ${part.items.length} من ${part.count}]', endQuestion: endQuestion));
        }
      }
    }
    body.add(para(paper.footer1, bold: true));
    body.add(para(paper.footer2, bold: true));
    if (paper.teacherRight.isNotEmpty || paper.teacherLeft.isNotEmpty) {
      String teacherCell(String value, String jc) => '<w:tc><w:tcPr><w:tcW w:w="5193" w:type="dxa"/></w:tcPr>'
        '<w:p><w:pPr><w:bidi/><w:jc w:val="$jc"/><w:spacing w:before="0" w:after="0" '
        'w:line="${(paper.lineSpacing.clamp(1, 2.6) * 240).round()}" w:lineRule="auto"/><w:keepLines/></w:pPr>${runs(value, true)}</w:p></w:tc>';
      body.add('<w:tbl><w:tblPr><w:bidiVisual/><w:tblW w:w="10386" w:type="dxa"/><w:tblLayout w:type="fixed"/></w:tblPr>'
        '<w:tblGrid><w:gridCol w:w="5193"/><w:gridCol w:w="5193"/></w:tblGrid><w:tr>'
        '${teacherCell(paper.teacherRight, 'right')}${teacherCell(paper.teacherLeft, 'left')}</w:tr></w:tbl>');
    }
    final document = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>${body.join()}'
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="700" w:right="760" w:bottom="700" w:left="760"/></w:sectPr></w:body></w:document>';
    return buildStoredZip({
      '[Content_Types].xml': utf8.encode('<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>'),
      '_rels/.rels': utf8.encode('<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>'),
      'word/document.xml': utf8.encode(document),
    });
  }

  static Future<String> save(Uint8List bytes, String name, String extension, String mime) async {
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      final location = await getSaveLocation(suggestedName: '$name.$extension', acceptedTypeGroups: [XTypeGroup(label: extension.toUpperCase(), extensions: [extension])]);
      if (location == null) return 'أُلغي الحفظ';
      final path = location.path.toLowerCase().endsWith('.$extension') ? location.path : '${location.path}.$extension';
      await File(path).writeAsBytes(bytes, flush: true); return 'تم الحفظ: $path';
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name.$extension'); await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles([XFile(file.path, mimeType: mime, name: '$name.$extension')], subject: 'أسئلة الكيمياء');
    return 'تم تجهيز الملف للمشاركة';
  }
  /// Flattens a rasterized page onto an opaque white background so the
  /// saved PNG is a true high-resolution white page (never transparent).
  /// Every pixel is blended over white explicitly: relying on alpha
  /// compositing alone leaves fully-transparent page pixels transparent.
  static Uint8List flattenOnWhite(Uint8List pngBytes) {
    try {
      final decoded = img.decodeImage(pngBytes);
      if (decoded == null) return pngBytes;
      final out = decoded.convert(numChannels: 4);
      for (var y = 0; y < out.height; y++) {
        for (var x = 0; x < out.width; x++) {
          final pixel = out.getPixel(x, y);
          final a = pixel.a;
          if (a == 255) continue;
          final alpha = a / 255.0;
          final inv = 1 - alpha;
          out.setPixelRgba(x, y,
            (pixel.r * alpha + 255 * inv).round(),
            (pixel.g * alpha + 255 * inv).round(),
            (pixel.b * alpha + 255 * inv).round(), 255);
        }
      }
      return Uint8List.fromList(img.encodePng(out));
    } catch (_) {
      return pngBytes;
    }
  }

  static Future<String> images(ExamPaper paper, {bool answers = false}) async {
    final bytes = await pdf(paper, answers: answers);
    final images = <Uint8List>[];
    await for (final page in Printing.raster(bytes, dpi: 300)) { images.add(flattenOnWhite(await page.toPng())); }
    if (images.isEmpty) return 'لم تُنتج صفحات';
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      final folder = await getDirectoryPath(confirmButtonText: 'حفظ الصور هنا');
      if (folder == null) return 'أُلغي الحفظ';
      for (var i = 0; i < images.length; i++) { await File('$folder${Platform.pathSeparator}chemistry-${i + 1}.png').writeAsBytes(images[i], flush: true); }
      return 'تم حفظ ${images.length} صور في $folder';
    }
    final dir = await getTemporaryDirectory();
    final files = <XFile>[];
    for (var i = 0; i < images.length; i++) {
      final file = File('${dir.path}/chemistry-${i + 1}.png'); await file.writeAsBytes(images[i], flush: true);
      files.add(XFile(file.path, mimeType: 'image/png', name: 'chemistry-${i + 1}.png'));
    }
    await Share.shareXFiles(files, subject: 'أسئلة الكيمياء'); return 'تم تجهيز ${images.length} صور للمشاركة';
  }
}
