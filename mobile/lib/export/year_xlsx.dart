// The Yearly Report as an Excel (.xlsx) workbook: a Summary sheet, Each day, and (when ticked) Overtime,
// Attendance and a Training sheet with one row per person and one column per course.
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../about/ownership.dart';
import '../data/fmt.dart';
import '../data/models.dart';
import '../data/year_report.dart';

class YearXlsx {
  YearXlsx._();

  /// Cell styles in styles.xml: 0 normal, 1 bold, 2 bold heading row (grey fill), 3 green bold, 4 red bold, 5 amber bold.
  static const _normal = 0, _bold = 1, _head = 2, _yes = 3, _no = 4, _amber = 5;

  static Uint8List write(Project p, ReportPeriod period, String by, int at) {
    final y = YearReport.forPeriod(p, period);
    final sheets = <(String, _Sheet)>[];

    final sum = _Sheet([46, 18]);
    sum.row([period.title], _bold);
    final place = [p.name, p.location].where((s) => s.isNotEmpty).join(' · ');
    if (place.isNotEmpty) sum.row([place], _normal);
    sum.row(['Generated ${Fmt.longStamp(at)} by $by'], _normal);
    sum.skip();
    final trends = y.trends();
    if (trends.isNotEmpty) {
      sum.row(['Trends'], _head);
      for (final t in trends) {
        sum.row([t], _normal);
      }
      sum.skip();
    }
    final avg = y.averageCompletion;
    sum.row(['Fields'], _head);
    sum.pair('Days logged', y.days.length);
    sum.pair('Average completion per day (%)', avg);
    sum.pair('Fields completed', y.fieldsDone);
    sum.pair('Fields in all', y.fieldsTotal);
    sum.pair('Carried over to the next day', y.carried);
    sum.pair('Left unfinished', y.unfinished);
    sum.pair('Delays recorded', y.delays);
    if (p.year.overtime) {
      sum.skip();
      sum.row(['Overtime'], _head);
      sum.pair('Overtime days', y.overtimeDays);
      sum.pair('People on overtime (all days added up)', y.overtimePeopleDays);
    }
    if (p.year.attendance) {
      sum.skip();
      sum.row(['Attendance'], _head);
      sum.pair('Days with attendance taken', y.attendance.length);
      final bands = y.bandCounts;
      for (var i = 0; i < attendanceBands.length; i++) {
        sum.pair('Days at ${attendanceBands[i].$1}', bands[i]);
      }
      sum.pair('Call-ins', y.calledIn);
      sum.pair('AWOL', y.awol);
      sum.pair('Days booked off (Vacation or Off)', y.bookedOff);
    }
    sheets.add(('Summary', sum));

    final ot = p.year.overtime, att = p.year.attendance;
    final parts = _Sheet([
      20,
      8,
      10,
      10,
      9,
      if (ot) 10,
      if (att) ...[12, 10, 8],
    ]);
    parts.row([
      period.partWord,
      'Days',
      'Done %',
      'Carried',
      'Delays',
      if (ot) 'OT days',
      if (att) ...['Attend. %', 'Call-ins', 'AWOL'],
    ], _head);
    for (final x in y.breakdown()) {
      parts.cells([
        _C.text(x.label),
        _C.n(x.days.length),
        x.averageCompletion == null ? const _C.text('') : _C.n(x.averageCompletion!),
        _C.n(x.carried),
        _C.n(x.delays),
        if (ot) _C.n(x.overtimeDays),
        if (att) ...[
          x.averageAttendance == null ? const _C.text('') : _C.n(x.averageAttendance!),
          _C.n(x.calledIn),
          _C.n(x.awol),
        ],
      ]);
    }
    sheets.add((period.breakdownTitle, parts));

    final days = _Sheet([18, 13, 13, 11, 15, 13, 10]);
    days.row(['Day', 'Completed', 'Fields', '%', 'Carried over', 'Unfinished', 'Delays'], _head);
    for (final d in y.days) {
      days.cells([
        _C.text(d.date),
        _C.n(d.done),
        _C.n(d.total),
        d.percent == null ? _C.text('') : _C.n(d.percent!),
        _C.n(d.carried),
        _C.n(d.unfinished),
        _C.n(d.delays),
      ]);
    }
    sheets.add(('Each day', days));

    if (p.year.overtime) {
      final ot = _Sheet([18, 10, 40]);
      ot.row(['Day', 'People', 'Note'], _head);
      for (final o in y.overtime) {
        ot.cells([
          _C.text(o.date),
          _C.n(o.people),
          _C.text([if (o.byHand) 'Added by hand', if (o.note.isNotEmpty) o.note].join(' - ')),
        ]);
      }
      sheets.add(('Overtime', ot));
    }

    if (p.year.attendance) {
      final at = _Sheet([28, 16, 11, 9, for (final _ in y.missedWeekdaysShown) 12, 13]);
      // Days missed (No, Called in, AWOL) on each weekday follow, so trends like Mondays show.
      final ds = y.missedWeekdaysShown;
      at.row([
        'Name',
        'Days booked off',
        'Call-ins',
        'AWOL',
        for (final d in ds) 'Missed ${weekdayShort[d]}',
        'Missed in all',
      ], _head);
      for (final x in y.people) {
        at.cells([
          _C.text(x.name),
          _C.n(x.bookedOff),
          _C.n(x.calledIn),
          _C.n(x.awol),
          for (final d in ds) _C.n(x.missedByWeekday[d]),
          _C.n(x.missed),
        ]);
      }
      at.skip();
      at.row(['Day', 'Answered', 'There', '%'], _head);
      for (final d in y.attendance) {
        at.cells([_C.text(d.date), _C.n(d.answered), _C.n(d.present), _C.n(d.percent)]);
      }
      sheets.add(('Attendance', at));
    }

    if (p.year.training) {
      final tr = _Sheet([26, for (final _ in y.trainingCourses) 24]);
      tr.row(['Name', ...y.trainingCourses], _head);
      for (final who in y.trainingPeople) {
        tr.cells([
          _C.text(who),
          for (final c in y.trainingCourses)
            _C.text(YearReport.trainingCell(y.training[who]![c]), _status(y.training[who]![c])),
        ]);
      }
      sheets.add(('Training', tr));
    }

    return _zip(sheets, by);
  }

  static int _status(TrainRow? r) => switch (r?.status) {
    Training.completed => _yes,
    Training.inProgress => _amber,
    Training.failed => _no,
    _ => _normal,
  };

  static String _esc(String s) => s
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _col(int i) {
    var n = i + 1, s = '';
    while (n > 0) {
      final m = (n - 1) % 26;
      s = String.fromCharCode(0x41 + m) + s;
      n = (n - 1) ~/ 26;
    }
    return s;
  }

  static const _xmlHead = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';

  static Uint8List _zip(List<(String, _Sheet)> sheets, String by) {
    final types = StringBuffer(), rels = StringBuffer(), list = StringBuffer();
    final zip = Archive();
    for (var i = 0; i < sheets.length; i++) {
      final n = i + 1;
      types.write(
        '<Override PartName="/xl/worksheets/sheet$n.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
      );
      rels.write(
        '<Relationship Id="rId$n" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$n.xml"/>',
      );
      list.write('<sheet name="${_esc(sheets[i].$1)}" sheetId="$n" r:id="rId$n"/>');
      zip.addFile(ArchiveFile.string('xl/worksheets/sheet$n.xml', sheets[i].$2.xml()));
    }
    zip
      ..addFile(
        ArchiveFile.string(
          '[Content_Types].xml',
          '$_xmlHead<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
              '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
              '<Default Extension="xml" ContentType="application/xml"/>'
              '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
              '$types'
              '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
              '</Types>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          '_rels/.rels',
          '$_xmlHead<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
              '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
              '</Relationships>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          'xl/workbook.xml',
          '$_xmlHead<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
              'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>$list</sheets></workbook>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          'xl/_rels/workbook.xml.rels',
          '$_xmlHead<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$rels'
              '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
              '</Relationships>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          'xl/styles.xml',
          '$_xmlHead<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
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
      );
    return Ownership.tagged(zip, title: 'Yearly report', by: by);
  }
}

class _C {
  final String? s;
  final num? v;
  final int style;

  const _C.text(String this.s, [this.style = 0]) : v = null;
  const _C.n(num this.v) : s = null, style = 0;
}

class _Sheet {
  final List<double> widths;
  final _rows = StringBuffer();
  var _r = 0;

  _Sheet(this.widths);

  void skip() => _r++;

  void row(List<String> texts, int style) => cells([for (final t in texts) _C.text(t, style)]);

  void pair(String label, int? n) => cells([_C.text(label), n == null ? const _C.text('-') : _C.n(n)]);

  void cells(List<_C> cs) {
    _r++;
    _rows.write('<row r="$_r">');
    for (var i = 0; i < cs.length; i++) {
      final c = cs[i];
      final ref = '${YearXlsx._col(i)}$_r';
      final st = c.style == 0 ? '' : ' s="${c.style}"';
      if (c.v != null) {
        _rows.write('<c r="$ref"$st><v>${c.v}</v></c>');
      } else if ((c.s ?? '').isNotEmpty || c.style != 0) {
        _rows.write(
          '<c r="$ref" t="inlineStr"$st><is><t xml:space="preserve">${YearXlsx._esc(c.s ?? '')}</t></is></c>',
        );
      }
    }
    _rows.write('</row>');
  }

  String xml() {
    final cols = StringBuffer();
    for (var i = 0; i < widths.length; i++) {
      cols.write('<col min="${i + 1}" max="${i + 1}" width="${widths[i]}" customWidth="1"/>');
    }
    return '${YearXlsx._xmlHead}<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '${widths.isEmpty ? '' : '<cols>$cols</cols>'}<sheetData>$_rows</sheetData></worksheet>';
  }
}
