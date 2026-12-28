// PDF report (US Letter), drawn line by line like the Android app's PdfDocument version.
// Each field's photos sit right under it in rows, captioned once.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';

import '../about/ownership.dart';
import '../data/fmt.dart';
import '../data/models.dart';
import '../data/year_report.dart';
import '../data/rich.dart';
import 'photo_layout.dart';

class _Style {
  final double size;
  final int argb;
  final bool bold;
  final double spacing;

  const _Style(this.size, this.argb, {this.bold = false, this.spacing = 0});

  PdfColor get color => PdfColor.fromInt(argb);

  /// Line height like Android's StaticLayout with 1.12 line spacing.
  double get lineH => size * 1.172 * 1.12;

  /// Top of the line to the baseline.
  double get ascent => size * 0.928;
}

class ReportPdf {
  static const double _w = 612, _h = 792, _m = 44, _indent = 24;

  /// Photos sit side by side at this height (about 1.1 inches) and wrap to a new row.
  static const double photoH = PhotoLayout.reportH, photoGap = 8, captionH = 12;

  /// Print sharpness for report photos: 220 dpi is crisp on paper and screen, and keeps files emailable.
  static const double photoDpi = 220;

  static const _caps = _Style(8.5, 0xFF6B7685, spacing: 0.08);
  static const _title = _Style(22, 0xFF14233A, bold: true);
  static const _meta = _Style(10, 0xFF6B7685);
  static const _heading = _Style(13, 0xFF14233A, bold: true);
  static const _body = _Style(10.5, 0xFF1B2533);
  static const _small = _Style(8.5, 0xFF6B7685);
  static const _smallRed = _Style(8.5, 0xFFD93B3F);
  static const _tiny = _Style(7.5, 0xFF8A94A1);
  static const _smallGreen = _Style(8.5, 0xFF148A3A, bold: true);
  static const _smallBlue = _Style(8.5, 0xFF174A8B, bold: true);
  static const _otBold = _Style(9.5, 0xFF14233A, bold: true);
  static const _otYes = _Style(9.5, 0xFF148A3A, bold: true);
  static const _otNo = _Style(9.5, 0xFFC9353A, bold: true);
  static const _otAmber = _Style(9.5, 0xFFA15C00, bold: true);
  static const _cell = _Style(9, 0xFF1B2533);

  static final _line = PdfColor.fromInt(0xFFE2E6EB);
  static final _green = PdfColor.fromInt(0xFF1DB04B);
  static final _ring = PdfColor.fromInt(0xFFA3ACB7);
  static final _barTrack = PdfColor.fromInt(0xFFE4E7EC);

  final PdfDocument _doc = PdfDocument();
  late final PdfFont _regular = PdfFont.helvetica(_doc);
  late final PdfFont _boldFont = PdfFont.helveticaBold(_doc);
  PdfGraphics? _g;
  double _y = 0;
  int _pageNo = 0;
  final String _footerTitle;
  final String _photoDir;

  /// Photos already in the file (the same photo can be on a field and a note).
  final Map<String, PdfImage> _images = {};

  /// The log's date, so photo captions only show a date when it's a different day.
  String _logIso = '';

  /// The project being printed, to find Notes-tab notes and their formatting.
  Project? _project;

  ReportPdf._(this._footerTitle, this._photoDir) {
    // Hidden in the file's properties: made with this app, and whose it is.
    PdfInfo(
      _doc,
      title: _footerTitle,
      creator: 'Daily Work Flow',
      subject: Ownership.notice,
      keywords: 'Daily Work Flow ${Ownership.mark}',
      producer: 'Daily Work Flow',
    );
  }

  /// The day's report. [photoDir] is the folder the photo files are in.
  static Future<Uint8List> write(Project p, DailyLog log, String generatedBy, int generatedAt, String photoDir) {
    final r = ReportPdf._(log.displayTitle(), photoDir);
    r._render(p, log, generatedBy, generatedAt);
    return r._doc.save();
  }

  /// Just the Overtime tab as its own PDF, to send on its own.
  static Future<Uint8List> writeOvertime(Project p, String generatedBy, int generatedAt) {
    final r = ReportPdf._('Weekend overtime${p.name.isEmpty ? '' : ' - ${p.name}'}', '');
    final ot = p.overtime;
    r._newPage();
    const w = _w - 2 * _m;
    if (p.name.isNotEmpty) r._text(p.name.toUpperCase(), _caps, _m, w, 4);
    r._text('Weekend overtime', _title, _m, w, 6);
    r._text('Weekend of ${Fmt.weekendDay(ot.weekOf, 0)} to ${Fmt.weekendDay(ot.weekOf, 2)}', _meta, _m, w, 2);
    if (p.location.isNotEmpty) r._text(p.location, _meta, _m, w, 2);
    r._text('Generated ${Fmt.longStamp(generatedAt)} by $generatedBy', _meta, _m, w, 10);
    if (ot.filled().isEmpty && ot.notes.trim().isEmpty) {
      r._text('No one has signed up yet.', _body, _m, w, 4);
    } else {
      r._drawOvertime(p, true);
    }
    r._finishPage();
    return r._doc.save();
  }

  /// Just the day's Training sheet as its own PDF, to send on its own.
  static Future<Uint8List> writeTraining(Project p, String day, String generatedBy, int generatedAt) {
    final r = ReportPdf._('Training${p.name.isEmpty ? '' : ' - ${p.name}'}', '');
    final t = p.training;
    r._newPage();
    const w = _w - 2 * _m;
    r._text('Training', _title, _m, w, 6);
    r._text('${p.name.isEmpty ? '' : '${p.name} · '}${Fmt.longDay(day)}', _meta, _m, w, 2);
    r._text('Generated ${Fmt.longStamp(generatedAt)} by $generatedBy', _meta, _m, w, 10);
    if (t.reported().isEmpty && t.notes.trim().isEmpty) {
      r._text('No courses marked Completed, In progress or Failed yet.', _body, _m, w, 4);
    } else {
      r._drawTraining(p, day, true);
    }
    r._finishPage();
    return r._doc.save();
  }

  /// Just the Attendance tab as its own PDF, to send on its own.
  static Future<Uint8List> writeAttendance(Project p, String generatedBy, int generatedAt) {
    final r = ReportPdf._('Attendance${p.name.isEmpty ? '' : ' - ${p.name}'}', '');
    final a = p.attendance;
    r._newPage();
    const w = _w - 2 * _m;
    r._text('Attendance', _title, _m, w, 6);
    r._text('${p.name.isEmpty ? '' : '${p.name} · '}${Fmt.longDay(a.date)}', _meta, _m, w, 2);
    r._text('Generated ${Fmt.longStamp(generatedAt)} by $generatedBy', _meta, _m, w, 10);
    if (a.filled().isEmpty && a.notes.trim().isEmpty) {
      r._text('Nobody marked yet.', _body, _m, w, 4);
    } else {
      r._drawAttendance(p, true);
    }
    r._finishPage();
    return r._doc.save();
  }

  /// The Yearly Report tab as a PDF: fields, then overtime, attendance and training when ticked.
  static Future<Uint8List> writeYear(Project p, ReportPeriod period, String generatedBy, int generatedAt) {
    final y = YearReport.forPeriod(p, period);
    final r = ReportPdf._('${period.title}${p.name.isEmpty ? '' : ' - ${p.name}'}', '');
    r._newPage();
    const w = _w - 2 * _m;
    if (p.name.isNotEmpty) r._text(p.name.toUpperCase(), _caps, _m, w, 4);
    r._text(period.title, _title, _m, w, 6);
    if (p.location.isNotEmpty) r._text(p.location, _meta, _m, w, 2);
    r._text('Generated ${Fmt.longStamp(generatedAt)} by $generatedBy', _meta, _m, w, 14);

    final trends = y.trends();
    if (trends.isNotEmpty) {
      r._text('Trends', _heading, _m, w, 8);
      for (final t in trends) {
        r._ensure(16);
        r._text('•  $t', _body, _m, w, 3);
      }
      r._y += 10;
    }

    final avg = y.averageCompletion;
    r._text('Fields', _heading, _m, w, 8);
    r._yearStats([
      ('Days logged', '${y.days.length}'),
      ('Average completion per day', avg == null ? '-' : '$avg%'),
      ('Fields completed', '${y.fieldsDone} of ${y.fieldsTotal}'),
      ('Carried over to the next day', '${y.carried}'),
      ('Left unfinished', '${y.unfinished}'),
      ('Delays recorded', '${y.delays}'),
    ]);
    if (avg != null) {
      r._fillRRect(_m, r._y, w, 6, 3, _barTrack);
      if (avg > 0) r._fillRRect(_m, r._y, w * avg / 100, 6, 3, _green);
      r._y += 16;
    }

    if (!y.isEmpty) {
      r._ensure(90);
      r._text(period.breakdownTitle, _heading, _m, w, 8);
      final ot = p.year.overtime, att = p.year.attendance;
      final cols = <(String, double)>[
        (period.partWord, 0),
        ('Days', 0.07),
        ('Done %', 0.09),
        ('Carried', 0.09),
        ('Delays', 0.08),
        if (ot) ('OT days', 0.09),
        if (att) ...[('Attend. %', 0.1), ('Call-ins', 0.09), ('AWOL', 0.08)],
      ];
      final rest = cols.skip(1).fold<double>(0, (s, c) => s + c.$2);
      r._yearTable([for (final c in cols) c.$1], [
        for (final x in y.breakdown())
          [
            x.label,
            '${x.days.length}',
            x.averageCompletion == null ? '-' : '${x.averageCompletion}%',
            '${x.carried}',
            '${x.delays}',
            if (ot) '${x.overtimeDays}',
            if (att) ...[x.averageAttendance == null ? '-' : '${x.averageAttendance}%', '${x.calledIn}', '${x.awol}'],
          ],
      ], [1 - rest, for (final c in cols.skip(1)) c.$2]);
    }

    if (p.year.overtime) {
      r._ensure(90);
      r._text('Overtime', _heading, _m, w, 8);
      r._yearStats([
        ('Overtime days', '${y.overtimeDays}'),
        ('People on overtime (all days added up)', '${y.overtimePeopleDays}'),
      ]);
      if (y.overtime.isNotEmpty) {
        r._yearTable(const ['Day', 'People', 'Note'], [
          for (final o in y.overtime)
            [Fmt.longDay(o.date), '${o.people}', [if (o.byHand) 'Added by hand', if (o.note.isNotEmpty) o.note].join(' - ')],
        ], const [0.32, 0.14, 0.54]);
      }
    }

    if (p.year.attendance) {
      r._ensure(140);
      r._text('Attendance', _heading, _m, w, 8);
      final bands = y.bandCounts;
      r._yearStats([
        ('Days with attendance taken', '${y.attendance.length}'),
        for (var i = 0; i < attendanceBands.length; i++) (attendanceBands[i].$1, Fmt.plural(bands[i], 'day', 'days')),
        ('Call-ins', '${y.calledIn}'),
        ('AWOL', '${y.awol}'),
        ('Days booked off (Vacation or Off)', '${y.bookedOff}'),
      ]);
      if (y.people.isNotEmpty) {
        r._yearTable(const ['Name', 'Days booked off', 'Call-ins', 'AWOL'], [
          for (final x in y.people) [x.name, '${x.bookedOff}', '${x.calledIn}', '${x.awol}'],
        ], const [0.43, 0.21, 0.18, 0.18]);
      }
      final missed = [for (final x in y.people) if (x.missed > 0) x];
      if (missed.isNotEmpty) {
        r._ensure(80);
        r._text('Days missed by weekday', _otBold, _m, w, 6);
        final ds = y.missedWeekdaysShown;
        final cw = 0.6 / (ds.length + 1);
        r._yearTable([
          'Name',
          for (final d in ds) weekdayShort[d],
          'Total',
        ], [
          for (final x in missed) [x.name, for (final d in ds) '${x.missedByWeekday[d]}', '${x.missed}'],
          ['Everyone', for (final d in ds) '${y.missedByWeekday[d]}', '${missed.fold(0, (s, x) => s + x.missed)}'],
        ], [0.4, for (var i = 0; i <= ds.length; i++) cw]);
        r._text('Missed: No, Called in or AWOL. Vacation and Off are booked off, not missed.', _small, _m, w, 4);
      }
      r._text('Counted as there: Yes, Late, Left early and Step up.', _small, _m, w, 10);
    }

    if (p.year.training) {
      r._ensure(90);
      r._text('Training', _heading, _m, w, 8);
      if (y.trainingPeople.isEmpty) {
        r._text('No training marked Completed, In progress or Failed in this ${period.kind.name}.', _body, _m, w, 8);
      } else {
        // Four courses side by side at most; more continue in another table with the names again.
        for (var c = 0; c < y.trainingCourses.length; c += 4) {
          final cs = y.trainingCourses.sublist(c, math.min(c + 4, y.trainingCourses.length));
          final cw = 0.74 / cs.length;
          r._yearTable(['Name', ...cs], [
            for (final who in y.trainingPeople)
              [who, for (final course in cs) YearReport.trainingCell(y.training[who]![course])],
          ], [0.26, for (final _ in cs) cw], wrapHead: true);
        }
      }
    }
    r._finishPage();
    return r._doc.save();
  }

  /// Label and number lines for the yearly report.
  void _yearStats(List<(String, String)> lines) {
    const w = _w - 2 * _m;
    for (final (label, value) in lines) {
      _ensure(18);
      _drawString(label, _body, _m, _y + 11);
      _drawString(value, _otBold, _m + w - _measure(value, _otBold), _y + 11);
      _y += 16;
    }
    _y += 6;
  }

  /// A simple table with a grey heading row; [widths] are parts of the page width.
  void _yearTable(List<String> head, List<List<String>> rows, List<double> widths, {bool wrapHead = false}) {
    const w = _w - 2 * _m, rowH = 18.0;
    final xs = <double>[_m];
    for (final f in widths) {
      xs.add(xs.last + f * w);
    }
    // The heading can take two lines (long course names).
    final headLines = [for (var i = 0; i < head.length; i++) wrapHead ? _wrap(head[i], _otBold, xs[i + 1] - xs[i] - 8) : [head[i]]];
    final headH = rowH + (headLines.map((l) => math.min(l.length, 3)).reduce(math.max) - 1) * 11.0;
    void heading() {
      _fillRect(_m, _y, w, headH, _barTrack);
      for (var i = 0; i < head.length; i++) {
        final lines = headLines[i].take(3).toList();
        for (var k = 0; k < lines.length; k++) {
          _drawString(_ellipsize(lines[k], _otBold, xs[i + 1] - xs[i] - 8), _otBold, xs[i] + 4, _y + 12.5 + k * 11);
        }
      }
      _y += headH;
    }

    _ensure(headH + rowH * 2);
    heading();
    for (final row in rows) {
      if (_y + rowH > _h - _m - 18) {
        _finishPage();
        _newPage();
        heading();
      }
      _hLine(_m, _m + w, _y);
      for (var i = 0; i < row.length && i < head.length; i++) {
        final v = row[i];
        final st = v.startsWith(Training.completed)
            ? _otYes
            : v.startsWith(Training.failed)
            ? _otNo
            : v.startsWith(Training.inProgress)
            ? _otAmber
            : _cell;
        _drawString(_ellipsize(v, st, xs[i + 1] - xs[i] - 8), st, xs[i] + 4, _y + 12.5);
      }
      _y += rowH;
    }
    _y += 12;
  }

  /// Just the Sea Can Movements tab as its own PDF, to send on its own.
  static Future<Uint8List> writeSeaCans(Project p, String generatedBy, int generatedAt) {
    final title = 'Sea can movements${p.name.isEmpty ? '' : ' - ${p.name}'}';
    final r = ReportPdf._(title, '');
    r._newPage();
    const w = _w - 2 * _m;
    r._text(title, _title, _m, w, 6);
    if (p.location.isNotEmpty) r._text(p.location, _meta, _m, w, 2);
    r._text('Generated ${Fmt.longStamp(generatedAt)} by $generatedBy', _meta, _m, w, 10);
    if (p.filledSeaCans().isEmpty) {
      r._text('No sea cans entered yet.', _body, _m, w, 4);
    } else {
      r._drawSeaCans(p, true);
    }
    r._finishPage();
    return r._doc.save();
  }

  void _render(Project p, DailyLog log, String by, int at) {
    _logIso = log.date;
    _project = p;
    _newPage();
    const w = _w - 2 * _m;
    if (p.name.isNotEmpty) _text(p.name.toUpperCase(), _caps, _m, w, 4);
    _text(log.displayTitle(), _title, _m, w, 6);
    if (p.location.isNotEmpty) _text(p.location, _meta, _m, w, 2);
    _text('Generated ${Fmt.longStamp(at)} by $by', _meta, _m, w, 14);

    final done = log.doneCount(), total = log.tasks.length;
    _text('$done/$total fields completed', _heading, _m, w, 6);
    _fillRRect(_m, _y, w, 6, 3, _barTrack);
    if (total > 0 && done > 0) _fillRRect(_m, _y, w * done / total, 6, 3, _green);
    _y += 14;
    final people = log.people();
    if (people.isNotEmpty) _text('Crew: ${Fmt.join(people)}', _meta, _m, w, 4);
    _y += 8;
    _hLine(_m, _w - _m, _y);
    _y += 16;

    for (final g in Task.reportGroups(log.tasks, p.areaNames)) {
      if (g.key.isNotEmpty) {
        // Keep the area heading with its first field.
        final first = g.value.first;
        _ensure(
          math.min(
            math.max(70, _heading.lineH + 8 + _keep(first, _photoRows(first.photos, _w - 2 * _m - _indent))),
            _h - 2 * _m - 40,
          ),
        );
        _text('${g.key} (${g.value.length})', _heading, _m, w, 8);
      }
      for (final t in g.value) {
        _drawTask(t);
      }
    }
    _drawExtras(log);
    _drawOvertime(p, false);
    _drawAttendance(p, false);
    _drawTraining(p, log.date, false);
    _drawSeaCans(p, false);
    _drawDocs(log);
    _finishPage();
    _drawDocPages(log);
  }

  /// The day's documents that go with the report: each name, and how it's included.
  void _drawDocs(DailyLog log) {
    final list = log.docs.where((d) => d.inReport).toList();
    if (list.isEmpty) return;
    const w = _w - 2 * _m;
    _ensure(60);
    _y += 6;
    _text('Documents', _heading, _m, w, 8);
    for (final d in list) {
      _ensure(24);
      _text('${d.title}  (${d.reportNote()})', _body, _m + _indent, w - _indent, 4);
    }
  }

  /// Pages of documents set to "Pages in the report", one page each at the end, with the name on top.
  void _drawDocPages(DailyLog log) {
    for (final d in log.docs.where((d) => d.report == DayDoc.pages)) {
      final pics = d.pagePictures.isEmpty && d.kind == DayDoc.photo ? [d.fileName] : d.pagePictures;
      for (var i = 0; i < pics.length; i++) {
        _newPage();
        const w = _w - 2 * _m;
        _text(pics.length > 1 ? '${d.title} (page ${i + 1} of ${pics.length})' : d.title, _heading, _m, w, 8);
        final boxH = _h - _m - 30 - _y;
        final e = PhotoLayout.encode(File('$_photoDir/${pics[i]}'), (w * 150 / 72).round(), (boxH * 150 / 72).round());
        if (e == null) {
          _text('(Document page missing)', _smallRed, _m, w, 4);
        } else {
          final scale = math.min(w / e.width, boxH / e.height);
          final dw = e.width * scale, dh = e.height * scale;
          final im = PdfImage.jpeg(_doc, image: e.jpeg, orientation: PdfImageOrientation.topLeft);
          _g!.drawImage(im, _m + (w - dw) / 2, _h - (_y + dh), dw, dh);
        }
        _finishPage();
      }
    }
  }

  /// Weekend overtime table. In the daily report only when ticked; force draws it regardless.
  void _drawOvertime(Project p, bool force) {
    final ot = p.overtime;
    final rows = ot.filled();
    final notes = ot.notes.trim();
    if ((!force && !ot.include) || (rows.isEmpty && notes.isEmpty)) return;
    const w = _w - 2 * _m, rowH = 20.0, nameW = w * 0.40, dayW = (w - nameW) / 5;
    _ensure(70 + rowH * 2);
    _y += 6;
    _text('Weekend overtime', _heading, _m, w, 8);
    if (rows.isEmpty) {
      _drawOvertimeNotes(notes, w);
      return;
    }
    // header
    _fillRect(_m, _y, w, rowH, _barTrack);
    _drawString('Name', _otBold, _m + 6, _y + 13.5);
    const heads = ['Fri', 'Sat', 'Sun', 'Hours', 'Confirmed'];
    for (var d = 0; d < 5; d++) {
      _drawString(heads[d], _otBold, _m + nameW + d * dayW + (dayW - _measure(heads[d], _otBold)) / 2, _y + 13.5);
    }
    _y += rowH;
    for (final r in rows) {
      final c = r.comment.trim().replaceAll('\n', ' ');
      final commentH = c.isEmpty ? 0.0 : _richWrap('Comment: $c', _charStyles('Comment: $c', const []), _small, w - 12).length * _small.lineH + 4;
      // Keep the person and their comment together, so the shading covers both.
      _ensure(math.min(rowH + commentH, _h - 2 * _m - 40));
      // Confirmed Yes: pale green behind the person's row and comment; No: pale red.
      final shade = Overtime.shade(r.confirmed);
      if (shade != null) _fillRect(_m, _y, w, rowH + commentH, PdfColor.fromInt(shade));
      _hLine(_m, _m + w, _y);
      _drawString(_ellipsize(r.name, _body, nameW - 10), _body, _m + 6, _y + 13.5);
      final v = [r.fri, r.sat, r.sun, r.hours, r.confirmed];
      for (var d = 0; d < 5; d++) {
        final s = v[d].isEmpty ? '-' : v[d];
        final tp = v[d] == Overtime.yes
            ? _otYes
            : v[d] == Overtime.no
            ? _otNo
            : _small;
        _drawString(s, tp, _m + nameW + d * dayW + (dayW - _measure(s, tp)) / 2, _y + 13.5);
      }
      _y += rowH;
      if (c.isNotEmpty) {
        _ensure(16);
        _richText('Comment: $c', const [], _small, _m + 6, w - 12, 4);
      }
    }
    _ensure(rowH);
    _hLine(_m, _m + w, _y);
    _drawString('Yes total', _otBold, _m + 6, _y + 13.5);
    for (var d = 0; d < 5; d++) {
      if (d == 3) continue; // no total under Hours
      final s = '${d == 4 ? ot.confirmedCount() : ot.yesCount(d)}';
      _drawString(s, _otYes, _m + nameW + d * dayW + (dayW - _measure(s, _otYes)) / 2, _y + 13.5);
    }
    _y += rowH + 10;
    _drawOvertimeNotes(notes, w);
  }

  /// Attendance table: Name, Here? and Comment, then how many of each answer and the notes.
  /// In the daily report only when ticked and someone is on it; force draws it regardless.
  void _drawAttendance(Project p, bool force) {
    final a = p.attendance;
    final rows = a.filled();
    final notes = a.notes.trim();
    if (force ? rows.isEmpty && notes.isEmpty : !a.include || rows.isEmpty) return;
    const w = _w - 2 * _m, rowH = 20.0, nameW = w * 0.40, stW = w * 0.22, comW = w - nameW - stW;
    _ensure(70 + rowH * 2);
    _y += 6;
    // The sheet on its own already has the title and date at the top.
    if (!force) _text('Attendance ${Fmt.longDay(a.date)}', _heading, _m, w, 8);
    if (rows.isNotEmpty) {
      _fillRect(_m, _y, w, rowH, _barTrack);
      _drawString('Name', _otBold, _m + 6, _y + 13.5);
      _drawString('Here?', _otBold, _m + nameW + (stW - _measure('Here?', _otBold)) / 2, _y + 13.5);
      _drawString('Comment', _otBold, _m + nameW + stW + 6, _y + 13.5);
      _y += rowH;
      for (final r in rows) {
        _ensure(rowH);
        _hLine(_m, _m + w, _y);
        _drawString(_ellipsize(r.name, _body, nameW - 10), _body, _m + 6, _y + 13.5);
        final s = r.status.isEmpty ? '-' : r.status;
        final tp = r.status == Attendance.yes
            ? _otYes
            : r.status == Attendance.no || r.status == 'AWOL'
            ? _otNo
            : r.status.isEmpty
            ? _small
            : _body;
        _drawString(s, tp, _m + nameW + (stW - _measure(s, tp)) / 2, _y + 13.5);
        final c = r.comment.trim().replaceAll('\n', ' ');
        if (c.isNotEmpty) {
          _drawRichLine(c, _charStyles(c, const []), _body, 0, c.length, _m + nameW + stW + 6, _y + 13.5,
              maxX: _m + nameW + stW + comW - 4);
        }
        _y += rowH;
      }
      _hLine(_m, _m + w, _y);
      final sum = a.summary();
      if (sum.isNotEmpty) {
        _y += 6;
        _text(sum, _otBold, _m, w, 4);
      }
      _y += 10;
    }
    _drawOvertimeNotes(notes, w);
  }

  /// Training table: Name, Course #, Course, Due date, Status, Updated (when the status was set). In the daily report only when ticked;
  /// force draws it regardless. Overdue dates (not completed) are red.
  void _drawTraining(Project p, String day, bool force) {
    final t = p.training;
    // Only courses with progress (Completed, In progress, Failed); ones with no status aren't tracked.
    final rows = t.reported();
    final notes = t.notes.trim();
    if (force ? rows.isEmpty && notes.isEmpty : !t.include || rows.isEmpty) return;
    const w = _w - 2 * _m, rowH = 20.0;
    final cols = [w * 0.18, w * 0.09, w * 0.33, w * 0.13, w * 0.13, w * 0.14];
    double x(int i) => _m + cols.take(i).fold(0.0, (a, b) => a + b);
    const heads = ['Name', 'Course #', 'Course', 'Due date', 'Status', 'Updated'];
    _ensure(70 + rowH * 2);
    _y += 6;
    if (!force) _text('Training', _heading, _m, w, 8);
    if (rows.isNotEmpty) {
      _fillRect(_m, _y, w, rowH, _barTrack);
      for (var i = 0; i < heads.length; i++) {
        _drawString(heads[i], _otBold, x(i) + 6, _y + 13.5);
      }
      _y += rowH;
      for (final r in rows) {
        // Long course names wrap onto more lines; the row grows to fit.
        final course = r.course.trim();
        final lines = course.isEmpty ? const <(int, int)>[] : _richWrap(course, _charStyles(course, const []), _cell, cols[2] - 10);
        final when = r.statusWhen();
        final h = math.max(math.max(rowH, lines.length * _cell.lineH + 8), when == null ? 0.0 : 2 * _small.lineH + 8);
        _ensure(h);
        // Completed: the row shaded pale green; failed: pale red.
        final shade = Training.shade(r.status);
        if (shade != null) _fillRect(_m, _y, w, h, PdfColor.fromInt(shade));
        _hLine(_m, _m + w, _y);
        _drawString(_ellipsize(r.name, _cell, cols[0] - 10), _cell, x(0) + 6, _y + 13.5);
        _drawString(_ellipsize(r.courseId, _cell, cols[1] - 10), _cell, x(1) + 6, _y + 13.5);
        for (var i = 0; i < lines.length; i++) {
          final (a, b) = lines[i];
          _drawString(course.substring(a, b).trim(), _cell, x(2) + 6, _y + 13.5 + i * _cell.lineH);
        }
        final d = DateTime.tryParse(r.due);
        if (d != null) {
          _drawString(DateFormat('MMM d, yyyy', 'en_US').format(d), r.overdue(day) ? _otNo : _cell, x(3) + 6, _y + 13.5);
        }
        final st = r.status.isEmpty ? Training.notCompleted : r.status;
        final sp = r.status == Training.completed
            ? _otYes
            : r.status == Training.inProgress
            ? _otAmber
            : r.status == Training.failed
            ? _otNo
            : _small;
        _drawString(st, sp, x(4) + 6, _y + 13.5);
        // When the status was set: the date, and the time under it.
        if (when != null) {
          _drawString(when.$1, _small, x(5) + 6, _y + 13.5);
          _drawString(when.$2, _small, x(5) + 6, _y + 13.5 + _small.lineH);
        }
        _y += h;
      }
      _hLine(_m, _m + w, _y);
      final sum = t.reportSummary();
      if (sum.isNotEmpty) {
        _y += 6;
        _text(sum, _otBold, _m, w, 4);
      }
      _y += 10;
    }
    _drawOvertimeNotes(notes, w);
  }

  static const double _canRowH = 20;

  /// Sea can table columns: Moves (number), Can #, From location, Current location, Weight.
  static const _canCols = [0.10, 0.32, 0.21, 0.21, 0.16];
  static const _canHeads = ['Moves', 'Can #', 'From location', 'Current location', 'Weight'];

  /// Sea can table. In the daily report only when ticked (with a heading); force draws just the table.
  void _drawSeaCans(Project p, bool force) {
    final cans = p.filledSeaCans();
    if (cans.isEmpty || (!force && !p.seaCanInclude)) return;
    const w = _w - 2 * _m, rowH = _canRowH;
    // Keep the heading with the table's header and first row.
    _ensure((force ? 0 : 6 + _heading.lineH + 8) + rowH * 2);
    if (!force) {
      _y += 6;
      _text('Sea can movements', _heading, _m, w, 8);
    }
    _seaCanHeader();
    for (var n = 1; n <= cans.length; n++) {
      final m = cans[n - 1];
      if (_y + rowH > _h - _m - 18) {
        _finishPage();
        _newPage();
        _seaCanHeader();
      }
      _hLine(_m, _m + w, _y);
      final v = ['$n', m.can.trim(), m.fromLocation(), m.toLocation(), m.weight.trim()];
      var x = _m;
      for (var i = 0; i < v.length; i++) {
        final cw = w * _canCols[i];
        final st = i == 1
            ? _otBold
            : v[i].isEmpty
            ? _small
            : _body;
        final s = v[i].isEmpty ? '–' : _ellipsize(v[i], st, cw - 10);
        // The sea can number reads from the left; the others are centred.
        final dx = i == 1 ? 6.0 : (cw - _measure(s, st)) / 2;
        _drawString(s, st, x + dx, _y + 13.5);
        x += cw;
      }
      _y += rowH;
    }
    _hLine(_m, _m + w, _y);
    _y += 8;
    _text(Fmt.plural(cans.length, 'sea can', 'sea cans'), _small, _m, w, 10);
  }

  /// The sea can table's header row: Moves, Can #, From location, Current location, Weight. Repeats on each page.
  void _seaCanHeader() {
    const w = _w - 2 * _m, rowH = _canRowH;
    _fillRect(_m, _y, w, rowH, _barTrack);
    var x = _m;
    for (var i = 0; i < _canHeads.length; i++) {
      final cw = w * _canCols[i];
      final s = _canHeads[i];
      _drawString(s, _otBold, x + (i == 1 ? 6.0 : (cw - _measure(s, _otBold)) / 2), _y + 13.5);
      x += cw;
    }
    _y += rowH;
  }

  void _drawOvertimeNotes(String notes, double w) {
    if (notes.isEmpty) return;
    _text('Notes', _otBold, _m, w, 3);
    for (final para in notes.split('\n')) {
      _richText(para.isEmpty ? ' ' : para, const [], _body, _m, w, 2);
    }
    _y += 8;
  }

  /// Links used, notes sent and templates used that were ticked for the report.
  void _drawExtras(DailyLog log) {
    final list = log.includedExtras();
    if (list.isEmpty) return;
    const w = _w - 2 * _m;
    _ensure(60);
    _text('Also today', _heading, _m, w, 8);
    for (final e in list) {
      const x = _m + _indent, iw = _w - _m - x;
      final time = DateFormat('h:mm a', 'en_US').format(DateTime.fromMillisecondsSinceEpoch(e.at));
      _ensure(30);
      _text('$time   ${e.label()}', _body, x, iw, 2);
      if (e.type == Extra.link && e.detail.isNotEmpty) _text(e.detail, _small, x, iw, 2);
      if (e.type == Extra.notify || e.type == Extra.note) {
        // A note from the Notes tab keeps its formatting and tags.
        final (d, runs) = _project?.extraDetail(e) ?? (e.detail.trim(), const <Run>[]);
        if (d.isNotEmpty) _richText(d, runs, _small, x, iw, 2);
      }
      if (e.photos.isNotEmpty) {
        _y += 6;
        _drawPhotoGrid(e.photos, _photoRows(e.photos, iw), x);
      }
      _y += 8;
    }
  }

  void _drawTask(Task t) {
    const x = _m + _indent, w = _w - _m - x;
    final titleText = t.title.isEmpty ? '(Untitled field)' : t.title;
    final titleStyles = _charStyles(titleText, const []);
    final head = _richWrap(titleText, titleStyles, _heading, w);
    final rows = t.photos.isEmpty ? null : _photoRows(t.photos, w);
    _ensure(math.min(_keep(t, rows), _h - 2 * _m - 40));

    final g = _g!;
    final cy = _y + _heading.ascent - _heading.size * 0.35;
    const cx = _m + 8;
    if (t.done) {
      g.setFillColor(_green);
      g.drawEllipse(cx, _h - cy, 7.5, 7.5);
      g.fillPath();
      g
        ..setStrokeColor(PdfColors.white)
        ..setLineWidth(1.8)
        ..setLineCap(PdfLineCap.round)
        ..setLineJoin(PdfLineJoin.round)
        ..moveTo(cx - 3.4, _h - (cy + 0.2))
        ..lineTo(cx - 0.9, _h - (cy + 2.7))
        ..lineTo(cx + 3.6, _h - (cy - 2.4))
        ..strokePath();
    } else {
      g
        ..setStrokeColor(_ring)
        ..setLineWidth(1.4)
        ..drawEllipse(cx, _h - cy, 6.8, 6.8)
        ..strokePath();
    }
    for (final (a, b) in head) {
      _ensure(_heading.lineH);
      _drawRichLine(titleText, titleStyles, _heading, a, b, x, _y + _heading.ascent);
      _y += _heading.lineH;
    }
    _y += 3;

    if (t.done) {
      _text('Completed by ${t.completedBy}, ${Fmt.stamp(t.completedAt)}', _small, x, w, 2);
    } else {
      _text('Not completed', _smallRed, x, w, 2);
    }
    if (t.delayed) {
      final (line, runs) = Rich.delayLine(t.delayReason, t.delayedBy, Fmt.stamp(t.delayedAt));
      _richText(line, runs, _small, x, w, 2);
      if (t.delayCleared) {
        final (cl, cr) = Rich.clearedLine(Fmt.stamp(t.delayClearedAt), t.delayClearedBy, t.delayGoAhead, t.delayLength());
        _richText(cl, cr, _small, x, w, 2);
      }
    }
    if (t.loadSecured) {
      final who = t.securedBy.isEmpty ? '' : ' by ${t.securedBy}, ${Fmt.stamp(t.securedAt)}';
      // Helvetica has no check mark character, so it's drawn.
      const tw = 10.0;
      final lines = _wrap('Load securement completed$who', _smallGreen, w - tw);
      _ensure(lines.length * _smallGreen.lineH);
      final by = _y + _smallGreen.ascent;
      g
        ..setStrokeColor(PdfColor.fromInt(0xFF148A3A))
        ..setLineWidth(1.2)
        ..setLineCap(PdfLineCap.round)
        ..setLineJoin(PdfLineJoin.round)
        ..moveTo(x + 0.5, _h - (by - 2.8))
        ..lineTo(x + 2.8, _h - (by - 0.4))
        ..lineTo(x + 7, _h - (by - 6))
        ..strokePath();
      _drawLines(lines, _smallGreen, x + tw);
      _y += 2;
    }
    if (t.nextShift) _text('Carries over to next shift', _smallBlue, x, w, 2);
    if (t.assignees.isNotEmpty) _text('Assigned: ${Fmt.join(t.assignees)}', _small, x, w, 2);
    if (t.notes.trim().isNotEmpty) {
      _y += 4;
      _richText(t.notes.trim(), t.notes.trim() == t.notes ? t.notesStyle : const [], _body, x, w, 2);
    }
    if (t.photosRequired && t.photos.isEmpty) _text('Photos required: none attached', _smallRed, x, w, 2);

    if (rows != null) {
      _y += 6;
      _drawPhotoGrid(t.photos, rows, x);
    }
    if (t.securedPhotosInReport && t.securedPhotos.isNotEmpty) {
      final sRows = _photoRows(t.securedPhotos, w);
      _y += 4;
      _ensure(_small.lineH + 8 + PhotoLayout.height(sRows.first) + captionH);
      _text('Load securement photos', _small, x, w, 2);
      _y += 4;
      _drawPhotoGrid(t.securedPhotos, sRows, x);
    }
    _y += 10;
    _ensure(12);
    _hLine(_m, _w - _m, _y);
    _y += 16;
  }

  /// Room to keep a field's title with its details and, when it has photos, the first row of them.
  double _keep(Task t, List<List<Cell>>? rows) {
    var keep =
        _wrap(t.title.isEmpty ? '(Untitled field)' : t.title, _heading, _w - 2 * _m - _indent).length * _heading.lineH +
        40;
    if (rows != null && rows.isNotEmpty) keep += 30 + PhotoLayout.height(rows.first) + captionH;
    return keep;
  }

  List<List<Cell>> _photoRows(List<Photo> photos, double width) {
    final sizes = [for (final p in photos) PhotoLayout.size(File('$_photoDir/${p.file}'))];
    return PhotoLayout.rows(sizes, width, photoH, photoGap, 90, minSlot: PhotoLayout.reportSlot);
  }

  /// Draws photos in rows that are only as tall as they need to be.
  void _drawPhotoGrid(List<Photo> photos, List<List<Cell>> rows, double x) {
    for (final row in rows) {
      final rowH = PhotoLayout.height(row);
      _ensure(rowH + captionH);
      for (final cell in row) {
        final p = photos[cell.index];
        _drawPhoto(p, File('$_photoDir/${p.file}'), x + cell.x, cell.w, cell.h);
      }
      _y += rowH + captionH + 4;
    }
  }

  void _drawPhoto(Photo p, File f, double left, double dw, double dh) {
    // Shrink the photo to photoDpi for its printed size, so it's sharp but the file stays small.
    final pw = (dw * photoDpi / 72).round(), ph = (dh * photoDpi / 72).round();
    final key = '${f.path}@${pw}x$ph';
    var im = _images[key];
    if (im == null) {
      final e = PhotoLayout.encode(f, pw, ph);
      if (e == null) {
        _drawString('(Photo missing)', _smallRed, left, _y + 12);
        return;
      }
      im = _images[key] = PdfImage.jpeg(_doc, image: e.jpeg, orientation: PdfImageOrientation.topLeft);
    }
    _g!.drawImage(im, left, _h - (_y + dh), dw, dh);
    final cap = PhotoLayout.caption(p, _logIso);
    final room = math.max(dw, PhotoLayout.reportSlot) + photoGap - 2;
    _drawString(_ellipsize(cap, _tiny, room), _tiny, left, _y + dh + 9);
  }

  // ----- text -----

  /// Helvetica only has the WinAnsi characters: map the common ones and replace the rest.
  static String clean(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      if (r == 0x09) {
        b.write(' ');
      } else if (r < 0x20 || (r >= 0x7F && r < 0xA0)) {
        continue;
      } else if (r <= 0xFF) {
        b.writeCharCode(r);
      } else {
        final m = _winAnsi[r];
        if (m != null) {
          b.writeCharCode(m);
        } else if ((r >= 0x2600 && r <= 0x27BF) || r >= 0x1F000 || (r >= 0xFE00 && r <= 0xFE0F) || r == 0x200D) {
          continue; // symbols and emoji: there's no way to draw them
        } else {
          b.write('?');
        }
      }
    }
    return b.toString();
  }

  static const _winAnsi = <int, int>{
    0x20AC: 0x80,
    0x201A: 0x82,
    0x0192: 0x83,
    0x201E: 0x84,
    0x2026: 0x85,
    0x2020: 0x86,
    0x2021: 0x87,
    0x02C6: 0x88,
    0x2030: 0x89,
    0x0160: 0x8A,
    0x2039: 0x8B,
    0x0152: 0x8C,
    0x017D: 0x8E,
    0x2018: 0x91,
    0x2019: 0x92,
    0x201C: 0x93,
    0x201D: 0x94,
    0x2022: 0x95,
    0x2013: 0x96,
    0x2014: 0x97,
    0x02DC: 0x98,
    0x2122: 0x99,
    0x0161: 0x9A,
    0x203A: 0x9B,
    0x0153: 0x9C,
    0x017E: 0x9E,
    0x0178: 0x9F,
    0x2212: 0x2D,
    0x00A0: 0x20,
    0x2010: 0x2D,
    0x2011: 0x2D,
    0x2032: 0x27,
    0x2033: 0x22,
  };

  PdfFont _font(_Style s) => s.bold ? _boldFont : _regular;

  double _measure(String s, _Style st) {
    if (s.isEmpty) return 0;
    final c = clean(s);
    return _font(st).stringMetrics(c).advanceWidth * st.size + st.spacing * st.size * c.length;
  }

  String _ellipsize(String s, _Style st, double room) {
    if (_measure(s, st) <= room) return s;
    var t = s;
    while (t.isNotEmpty && _measure('$t…', st) > room) {
      t = t.substring(0, t.length - 1);
    }
    return '$t…';
  }

  /// Word wrap to [width]; line breaks in the text are kept, over-long words are split.
  List<String> _wrap(String s, _Style st, double width) {
    final out = <String>[];
    for (final para in s.replaceAll('\r\n', '\n').replaceAll('\t', ' ').split('\n')) {
      var line = '';
      for (final word in para.split(' ')) {
        final next = line.isEmpty ? word : '$line $word';
        if (_measure(next, st) <= width) {
          line = next;
          continue;
        }
        if (line.isNotEmpty) out.add(line);
        line = word;
        while (line.length > 1 && _measure(line, st) > width) {
          var n = line.length - 1;
          while (n > 1 && _measure(line.substring(0, n), st) > width) {
            n--;
          }
          out.add(line.substring(0, n));
          line = line.substring(n);
        }
      }
      out.add(line);
    }
    return out;
  }

  void _text(String s, _Style st, double x, double width, double after) {
    final lines = _wrap(s, st, width);
    _ensure(math.min(lines.length * st.lineH, _h - 2 * _m - 40));
    _drawLines(lines, st, x);
    _y += after;
  }

  /// Draws wrapped lines from the current position; a very long text carries on to the next page.
  void _drawLines(List<String> lines, _Style st, double x) {
    for (final l in lines) {
      _ensure(st.lineH);
      _drawString(l, st, x, _y + st.ascent);
      _y += st.lineH;
    }
  }

  // ----- formatted text (bold, underline, colour, Delay and on hold) -----

  static const _richColours = {'yellow': 0xFFC99A00, 'orange': 0xFFE8730C, 'red': 0xFFD93B3F, 'green': 0xFF148A3A};
  static final _highlight = PdfColor.fromInt(0xFFFFE45C);

  _Style _richStyle(_Style st, RichStyle r) => _Style(
        st.size,
        r.colour.isEmpty ? st.argb : _richColours[r.colour]!,
        bold: st.bold || r.bold,
        spacing: st.spacing,
      );

  /// Width of text[a, b) drawn with its styles.
  double _richWidth(String text, List<RichStyle> styles, _Style st, int a, int b) {
    var w = 0.0;
    var i = a;
    while (i < b) {
      var j = i + 1;
      while (j < b && styles[j] == styles[i]) {
        j++;
      }
      w += _measure(text.substring(i, j), _richStyle(st, styles[i]));
      i = j;
    }
    return w;
  }

  /// Word wrap of formatted text: lines as [start, end) ranges of [text]. Line breaks are kept and an
  /// over-long word is split.
  List<(int, int)> _richWrap(String text, List<RichStyle> styles, _Style st, double width) {
    final out = <(int, int)>[];
    var p = 0;
    while (p <= text.length) {
      var nl = text.indexOf('\n', p);
      if (nl < 0) nl = text.length;
      var lineStart = p, lastFit = p, i = p;
      while (i < nl) {
        var wordEnd = text.indexOf(' ', i);
        if (wordEnd < 0 || wordEnd > nl) wordEnd = nl;
        if (_richWidth(text, styles, st, lineStart, wordEnd) <= width) {
          lastFit = wordEnd;
          i = wordEnd + 1;
          continue;
        }
        if (lastFit > lineStart) {
          // Start a new line with this word.
          out.add((lineStart, lastFit));
          lineStart = i;
          lastFit = i;
          continue;
        }
        // The word alone is too wide: split it.
        var n = wordEnd;
        while (n > lineStart + 1 && _richWidth(text, styles, st, lineStart, n) > width) {
          n--;
        }
        out.add((lineStart, n));
        lineStart = n;
        lastFit = n;
        i = n;
      }
      out.add((lineStart, lastFit < lineStart ? lineStart : lastFit));
      p = nl + 1;
    }
    return out;
  }

  List<RichStyle> _charStyles(String text, List<Run> runs) {
    final styles = List<RichStyle>.filled(text.length, RichStyle.plain);
    for (final seg in Rich.segments(text, runs)) {
      for (var i = seg.start; i < seg.end; i++) {
        styles[i] = seg.style;
      }
    }
    return styles;
  }

  /// Draws text[a, b) on one line with its styles, starting at [x], stopping at [maxX] (with "…").
  void _drawRichLine(String text, List<RichStyle> styles, _Style st, int a, int b, double x, double baseline,
      {double? maxX}) {
    var cx = x;
    var i = a;
    while (i < b) {
      var j = i + 1;
      while (j < b && styles[j] == styles[i]) {
        j++;
      }
      final rs = styles[i], ps = _richStyle(st, rs);
      var piece = text.substring(i, j);
      var w = _measure(piece, ps);
      var cut = false;
      if (maxX != null && cx + w > maxX) {
        piece = _ellipsize(piece, ps, maxX - cx);
        w = _measure(piece, ps);
        cut = true;
      }
      if (rs.highlight) _fillRect(cx, baseline - st.ascent, w, st.size * 1.15, _highlight);
      _drawString(piece, ps, cx, baseline);
      if (rs.underline) {
        _g!
          ..setStrokeColor(ps.color)
          ..setLineWidth(0.6)
          ..drawLine(cx, _h - (baseline + 1.5), cx + w, _h - (baseline + 1.5))
          ..strokePath();
      }
      cx += w;
      if (cut) return;
      i = j;
    }
  }

  /// Formatted text, wrapped to [width], like [_text].
  void _richText(String s, List<Run> runs, _Style st, double x, double width, double after) {
    final text = s.replaceAll('\r\n', '\n').replaceAll('\t', ' ');
    // Runs only line up with the text if nothing was replaced.
    final styles = _charStyles(text, text == s ? runs : const []);
    final lines = _richWrap(text, styles, st, width);
    _ensure(math.min(lines.length * st.lineH, _h - 2 * _m - 40));
    for (final (a, b) in lines) {
      _ensure(st.lineH);
      _drawRichLine(text, styles, st, a, b, x, _y + st.ascent);
      _y += st.lineH;
    }
    _y += after;
  }

  /// Text with its baseline at [baseline] (measured down from the top of the page).
  void _drawString(String s, _Style st, double x, double baseline) {
    final c = clean(s);
    if (c.trim().isEmpty) return;
    _g!
      ..setFillColor(st.color)
      ..drawString(_font(st), st.size, c, x, _h - baseline, charSpace: st.spacing * st.size);
  }

  // ----- shapes -----

  void _hLine(double x1, double x2, double y) {
    _g!
      ..setStrokeColor(_line)
      ..setLineWidth(0.8)
      ..setLineCap(PdfLineCap.butt)
      ..drawLine(x1, _h - y, x2, _h - y)
      ..strokePath();
  }

  void _fillRect(double x, double y, double w, double h, PdfColor c) {
    _g!
      ..setFillColor(c)
      ..drawRect(x, _h - y - h, w, h)
      ..fillPath();
  }

  void _fillRRect(double x, double y, double w, double h, double r, PdfColor c) {
    final rr = math.min(r, w / 2);
    _g!
      ..setFillColor(c)
      ..drawRRect(x, _h - y - h, w, h, rr, rr)
      ..fillPath();
  }

  // ----- pages -----

  void _ensure(double height) {
    if (_y + height > _h - _m - 18) {
      _finishPage();
      _newPage();
    }
  }

  void _newPage() {
    _pageNo++;
    final page = PdfPage(_doc, pageFormat: const PdfPageFormat(_w, _h));
    _g = page.getGraphics();
    _y = _m;
  }

  void _finishPage() {
    if (_g == null) return;
    const fy = _h - 24;
    final n = 'Page $_pageNo';
    final nw = _measure(n, _tiny);
    _drawString(_ellipsize(_footerTitle, _tiny, _w - 2 * _m - nw - 16), _tiny, _m, fy);
    _drawString(n, _tiny, _w - _m - nw, fy);
    // Invisible text (it can't be seen or printed, but it's in the file): the app's tag.
    _g!.drawString(_regular, 4, Ownership.tag, _m, 6, mode: PdfTextRenderingMode.invisible);
    _g = null;
  }
}
