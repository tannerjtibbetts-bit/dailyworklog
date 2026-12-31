import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:dailyworklog/data/models.dart';
import 'package:dailyworklog/export/export.dart';
import 'package:dailyworklog/export/report_docx.dart';
import 'package:dailyworklog/export/report_pdf.dart';
import 'package:dailyworklog/export/report_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Map<String, List<int>> _unzip(List<int> bytes) => {
      for (final f in ZipDecoder().decodeBytes(bytes).files)
        if (f.isFile) f.name: f.content,
    };

Future<String?> _pdfText(File f) async {
  try {
    final r = await Process.run('pdftotext', ['-layout', f.path, '-']);
    return r.exitCode == 0 ? r.stdout as String : null;
  } catch (_) {
    return null;
  }
}

void main() {
  final day = DateTime(2026, 12, 27, 7, 32).millisecondsSinceEpoch;
  late Directory tmp;
  late Project p;
  late DailyLog log;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('docs_test');
    final pic = img.Image(width: 300, height: 400)..clear(img.ColorRgb8(200, 220, 240));
    File('${tmp.path}/plan.jpg').writeAsBytesSync(img.encodeJpg(pic));
    p = Project()..name = 'B44';
    log = DailyLog()..date = '2026-12-27';
    log.tasks.add(Task()..title = 'Torque checks');
    log.docs.addAll([
      DayDoc()
        ..title = 'Lifting plan'
        ..fileName = 'plan.jpg'
        ..kind = DayDoc.photo
        ..report = DayDoc.pages,
      DayDoc()
        ..title = 'Permit'
        ..fileName = 'permit.pdf'
        ..kind = DayDoc.pdf
        ..report = DayDoc.file,
      DayDoc()
        ..title = 'Crane cert'
        ..fileName = 'cert.docx'
        ..kind = DayDoc.docx
        ..report = DayDoc.name,
      DayDoc()
        ..title = 'Private notes'
        ..fileName = 'x.xlsx'
        ..kind = DayDoc.xlsx
        ..report = DayDoc.none,
    ]);
    p.logs.add(log);
  });

  tearDownAll(() => tmp.deleteSync(recursive: true));

  test('day documents are saved with the log', () {
    final back = DailyLog.fromJson(jsonDecode(jsonEncode(log.toJson())) as Map<String, dynamic>);
    expect(back.docs.map((d) => '${d.title}/${d.report}/${d.kind}'),
        ['Lifting plan/pages/photo', 'Permit/file/pdf', 'Crane cert/name/docx', 'Private notes/none/xlsx']);
    expect(back.docs.first.canBePages, isTrue);
    expect(back.docs[2].canBePages, isFalse);
    // A day with no documents writes nothing extra (same file as before).
    expect((DailyLog()..date = '2026-12-27').toJson().containsKey('docs'), isFalse);
  });

  test('a separate file is sent under its document name', () {
    expect(Export.docFileName(log.docs[1]), 'Permit.pdf');
    expect(Export.docFileName(DayDoc()..title = 'Plan.pdf'..fileName = 'a1.pdf'), 'Plan.pdf');
  });

  test('PDF report lists the documents and adds the pages', () async {
    final bytes = await ReportPdf.write(p, log, 'Tester', day, tmp.path);
    final f = File('${tmp.path}/r.pdf')..writeAsBytesSync(bytes);
    final text = await _pdfText(f);
    if (text == null) return; // no pdftotext here
    expect(text, contains('Documents'));
    expect(text, contains('Lifting plan (pages added at the end of this report)'));
    expect(text, contains('Permit (sent as a separate file with this report)'));
    expect(text, contains('Crane cert (listed only)'));
    expect(text, isNot(contains('Private notes')));
    expect(text, contains('Page 2'));
  });

  test('Word report lists the documents and puts the page picture in', () {
    final files = _unzip(ReportDocx.write(p, log, 'Tester', day, tmp.path));
    final doc = utf8.decode(files['word/document.xml']!);
    expect(doc, contains('Crane cert  (listed only)'));
    expect(doc, contains('w:pageBreakBefore'));
    expect(files.keys.where((k) => k.startsWith('word/media/')), isNotEmpty);
    expect(doc, isNot(contains('Private notes')));
  });

  test('Excel report lists the documents', () {
    final sheet = utf8.decode(_unzip(ReportXlsx.write(p, log, 'Tester', day))['xl/worksheets/sheet1.xml']!);
    expect(sheet, contains('Documents'));
    expect(sheet, contains('Permit'));
    expect(sheet, isNot(contains('Private notes')));
  });
}
