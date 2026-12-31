// A day's Training sheet as a small Excel (.xlsx) file: Name / Course # / Course / Due date / Status, the counts
// and notes. Overdue due dates (not completed) are red.
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../data/fmt.dart';
import '../about/ownership.dart';
import '../data/models.dart';

class TrainingXlsx {
  TrainingXlsx._();

  /// Cell styles in styles.xml: 0 normal, 1 bold, 2 bold heading row (grey fill), 3 green bold, 4 red bold, 5 amber bold.
  static const _normal = 0, _bold = 1, _head = 2, _yes = 3, _no = 4, _amber = 5;

  /// [by] and [at] aren't printed, so the rows paste cleanly; they match the other exports' calls.
  static Uint8List write(Project p, String day, String by, int at) {
    final a = p.training;
    final rows = StringBuffer();
    var r = 0;

    void cell(String col, int row, String text, int style) {
      rows.write('<c r="$col$row" t="inlineStr"');
      if (style != _normal) rows.write(' s="$style"');
      rows.write('><is><t xml:space="preserve">${_esc(text)}</t></is></c>');
    }

    // A row of text cells starting at column A.
    void row(List<String> cells, int style) {
      r++;
      rows.write('<row r="$r">');
      for (var i = 0; i < cells.length; i++) {
        cell(String.fromCharCode(0x41 + i), r, cells[i], style);
      }
      rows.write('</row>');
    }

    row(['Training'], _bold);
    row(['Date: ${Fmt.longDay(day)}'], _normal);
    if (p.name.isNotEmpty) row([p.name], _normal);
    r++;
    row(['Name', 'Course #', 'Course', 'Due date', 'Status', 'Updated'], _head);
    // Only courses with progress (Completed, In progress, Failed); ones with no status aren't tracked.
    for (final o in a.reported()) {
      r++;
      rows.write('<row r="$r">');
      cell('A', r, o.name, _normal);
      if (o.courseId.isNotEmpty) cell('B', r, o.courseId, _normal);
      if (o.course.isNotEmpty) cell('C', r, o.course, _normal);
      if (o.due.isNotEmpty) cell('D', r, o.due, o.overdue(day) ? _no : _normal);
      cell('E', r, o.status.isEmpty ? Training.notCompleted : o.status, _style(o.status));
      if (o.statusWhenText().isNotEmpty) cell('F', r, o.statusWhenText(), _normal);
      rows.write('</row>');
    }
    r++;
    // How many of each.
    for (final (st, n) in [for (final s in Training.statuses) (s, a.count(s))]) {
      if (n == 0) continue;
      r++;
      rows.write('<row r="$r">');
      cell('A', r, st, _bold);
      rows.write('<c r="B$r"><v>$n</v></c>');
      rows.write('</row>');
    }
    if (a.notes.trim().isNotEmpty) {
      r++;
      row(['Notes'], _bold);
      for (final line in a.notes.trim().split('\n')) {
        row([line], _normal);
      }
    }

    const head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
    final sheet =
        '$head<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<cols><col min="1" max="1" width="26" customWidth="1"/>'
        '<col min="2" max="2" width="11" customWidth="1"/>'
        '<col min="3" max="3" width="56" customWidth="1"/>'
        '<col min="4" max="4" width="13" customWidth="1"/>'
        '<col min="5" max="5" width="15" customWidth="1"/><col min="6" max="6" width="20" customWidth="1"/></cols>'
        '<sheetData>$rows</sheetData></worksheet>';

    final zip = Archive()
      ..addFile(
        ArchiveFile.string(
          '[Content_Types].xml',
          '$head<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
              '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
              '<Default Extension="xml" ContentType="application/xml"/>'
              '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
              '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
              '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
              '</Types>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          '_rels/.rels',
          '$head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
              '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
              '</Relationships>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          'xl/workbook.xml',
          '$head<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
              'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
              '<sheets><sheet name="Training" sheetId="1" r:id="rId1"/></sheets></workbook>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          'xl/_rels/workbook.xml.rels',
          '$head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
              '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
              '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
              '</Relationships>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          'xl/styles.xml',
          '$head<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
              '<fonts count="5"><font><sz val="11"/><name val="Calibri"/></font>'
              '<font><b/><sz val="11"/><name val="Calibri"/></font>'
              '<font><b/><sz val="11"/><color rgb="FF148A3A"/><name val="Calibri"/></font>'
              '<font><b/><sz val="11"/><color rgb="FFC9353A"/><name val="Calibri"/></font>'
              '<font><b/><sz val="11"/><color rgb="FFA15C00"/><name val="Calibri"/></font></fonts>'
              '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
              '<fill><patternFill patternType="solid"><fgColor rgb="FFE4E7EC"/><bgColor indexed="64"/></patternFill></fill></fills>'
              '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
              '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
              '<cellXfs count="6">'
              '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
              '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
              '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
              '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
              '<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
              '<xf numFmtId="0" fontId="4" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
              '</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
              '</styleSheet>',
        ),
      )
      ..addFile(ArchiveFile.string('xl/worksheets/sheet1.xml', sheet));
    return Ownership.tagged(zip, title: 'Training', by: by);
  }

  static int _style(String v) => v == Training.completed
      ? _yes
      : v == Training.inProgress
      ? _amber
      : v == Training.failed
      ? _no
      : _normal;

  static String _esc(String s) => s
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}
