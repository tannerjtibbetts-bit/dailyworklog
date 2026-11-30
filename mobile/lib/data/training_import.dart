// Training rows pasted from a spreadsheet (copy the rows in Excel, paste in the app). Understands the
// training list's own headings (Name, Status, Course ID, Course, Due Date, new status) in any order, or
// rows in that order without headings. Surnames like "BRENNAN" are matched to the crew.
import 'forms.dart' show FormLine;
import 'models.dart';

class TrainingPaste {
  /// The rows read, the names not matched to anyone on the crew, and the courses seen.
  final List<TrainRow> rows;
  final List<String> unmatched;

  const TrainingPaste(this.rows, this.unmatched);
}

class TrainingImport {
  TrainingImport._();

  static List<String> _cells(String line) {
    if (line.contains('\t')) return line.split('\t').map((c) => c.trim()).toList();
    if (line.contains('|')) return line.split('|').map((c) => c.trim()).toList();
    if (line.contains(',')) return line.split(',').map((c) => c.trim()).toList();
    return [line.trim()];
  }

  /// "2026-11-27", "2026/11/27", "11/27/2026" (or "27/11/2026" when the first number is over 12) -> yyyy-MM-dd.
  static String date(String s) {
    final t = s.trim();
    var m = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(t);
    if (m != null) return _iso(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    m = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})').firstMatch(t);
    if (m != null) {
      var mo = int.parse(m[1]!), d = int.parse(m[2]!);
      if (mo > 12) (mo, d) = (d, mo);
      return _iso(int.parse(m[3]!), mo, d);
    }
    return '';
  }

  static String _iso(int y, int m, int d) {
    if (m < 1 || m > 12 || d < 1 || d > 31) return '';
    return '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
  }

  /// "Completed", "complete", "done" -> Completed; "in progress" -> In progress; anything else -> ''.
  static String status(String s) {
    final t = s.trim().toLowerCase();
    if (t.startsWith('complete') || t == 'done' || t == 'passed') return Training.completed;
    if (t.contains('progress') || t == 'started') return Training.inProgress;
    if (t.startsWith('fail')) return Training.failed;
    return '';
  }

  /// The crew member with this name: the same full name, or the only one with that surname. Otherwise ''.
  static String crewName(String name, List<String> crew) {
    final n = name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (n.isEmpty) return '';
    for (final c in crew) {
      if (c.trim().toLowerCase() == n) return c;
    }
    final bySurname = crew.where((c) {
      final lower = c.trim().toLowerCase();
      return lower.endsWith(' $n') || lower.split(' ').last == n;
    }).toList();
    return bySurname.length == 1 ? bySurname.single : '';
  }

  /// "HOEFNAGELS VAN DAMME" -> "Hoefnagels Van Damme".
  static String titleCase(String s) => s
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
      .join(' ');

  static TrainingPaste parse(String text, List<String> crew) {
    final lines = text.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
    // Column positions: name, courseId, course, due, status ("new status"). Defaults: the list's own order.
    var col = {'name': 0, 'courseId': 2, 'course': 3, 'due': 4, 'status': 5};
    var start = 0;
    if (lines.isNotEmpty) {
      final head = _cells(lines.first).map((c) => c.toLowerCase()).toList();
      if (head.any((h) => h.contains('name')) && head.any((h) => h.contains('cour'))) {
        final found = <String, int>{};
        for (var i = 0; i < head.length; i++) {
          final h = head[i];
          if (h.contains('new status') || h == 'done' || h.contains('my status')) {
            found['status'] = i;
          } else if (h.contains('name')) {
            found.putIfAbsent('name', () => i);
          } else if (h.contains('due')) {
            found['due'] = i;
          } else if (h.contains('cour') &&
              (h.contains('id') || h.contains('#') || h.contains('no') || h.contains('num') || RegExp(r'\bi$').hasMatch(h))) {
            found['courseId'] = i;
          } else if (h.contains('cour')) {
            found.putIfAbsent('course', () => i);
          }
        }
        col = {'name': -1, 'courseId': -1, 'course': -1, 'due': -1, 'status': -1, ...found};
        start = 1;
      }
    }
    String at(List<String> cells, String k) {
      final i = col[k] ?? -1;
      return i >= 0 && i < cells.length ? cells[i] : '';
    }

    final rows = <TrainRow>[];
    final unmatched = <String>[];
    for (final line in lines.skip(start)) {
      final cells = _cells(line);
      final raw = at(cells, 'name');
      final course = at(cells, 'course');
      if (raw.isEmpty && course.isEmpty) continue;
      var name = crewName(raw, crew);
      if (name.isEmpty && raw.isNotEmpty) {
        name = titleCase(raw);
        if (!unmatched.contains(name)) unmatched.add(name);
      }
      rows.add(TrainRow()
        ..name = name
        ..courseId = at(cells, 'courseId')
        ..course = course
        ..due = date(at(cells, 'due'))
        ..status = status(at(cells, 'status')));
    }
    return TrainingPaste(rows, unmatched);
  }

  /// Puts pasted rows on [sheet]: a row for the same person and course is updated (number, due date, and the
  /// status if one was given), others are added. Returns (added, updated).
  static (int, int) merge(Training sheet, List<TrainRow> pasted) {
    var added = 0, updated = 0;
    for (final r in pasted) {
      final same = sheet.rows.where((x) =>
          x.name.toLowerCase() == r.name.toLowerCase() && x.course.trim().toLowerCase() == r.course.trim().toLowerCase());
      if (same.isNotEmpty && r.name.isNotEmpty) {
        final x = same.first;
        if (r.courseId.isNotEmpty) x.courseId = r.courseId;
        if (r.due.isNotEmpty) x.due = r.due;
        if (r.status.isNotEmpty) x.setStatus(r.status);
        updated++;
      } else {
        // A status that came with the list counts as set now.
        if (r.status.isNotEmpty && r.statusAt.isEmpty) {
          final st = r.status;
          r.status = '';
          r.setStatus(st);
        }
        sheet.rows.add(r);
        added++;
      }
    }
    // Rows with no course (the blank ones the sheet started with) go, so the pasted list isn't mixed with them.
    if (added > 0) {
      sheet.rows.removeWhere((x) => x.course.trim().isEmpty && x.courseId.trim().isEmpty && x.due.isEmpty && x.status.isEmpty);
    }
    return (added, updated);
  }

  /// The training course list built into the app (assets/courses.txt): one "number | course" per line.
  static List<TrainCourse> courseList(String text) => [
        for (final line in text.split(RegExp(r'\r?\n')))
          if (line.trim().isNotEmpty && !line.trim().startsWith('#'))
            if (line.contains('|'))
              TrainCourse(line.split('|').first.trim(), line.split('|').skip(1).join('|').trim())
            else
              TrainCourse('', line.trim()),
      ];

  static final _dateIn = RegExp(r'(\d{4})\s*[-/.]\s*(\d{1,2})\s*[-/.]\s*(\d{1,2})');
  static final _number = RegExp(r'^\d{3,7}$');

  /// The list's own status column ("REQUAL PENDING" and the like): not ours, so left out.
  static bool _theirStatus(String cell) {
    final t = cell.trim().toUpperCase();
    return RegExp(r'^(RE-?QUAL\s+)?(PENDING|EXPIRED|OVERDUE|CURRENT|DUE)$').hasMatch(t) || t == 'REQUAL PENDING';
  }

  /// Rows read from a photo of the training list. [lines] are the text pieces read from the photo, with where they
  /// are; pieces at the same height make a row, read left to right. A course number that's already known puts in
  /// that course's exact name (fixing any misread words).
  static TrainingPaste fromLines(List<FormLine> lines, List<String> crew, List<TrainCourse> known) {
    final boxed = lines.where((l) => l.hasBox && l.text.trim().isNotEmpty).toList()
      ..sort((a, b) => (a.top + a.bottom).compareTo(b.top + b.bottom));
    if (boxed.isEmpty) return const TrainingPaste([], []);
    final heights = boxed.map((l) => l.height).toList()..sort();
    final h = heights[heights.length ~/ 2];
    // Group into rows: pieces whose middles are within about half a line of each other.
    final rows = <List<FormLine>>[];
    for (final l in boxed) {
      final mid = (l.top + l.bottom) / 2;
      final row = rows.isEmpty ? null : rows.last;
      if (row != null) {
        final rowMid = row.map((x) => (x.top + x.bottom) / 2).reduce((a, b) => a + b) / row.length;
        if ((mid - rowMid).abs() < h * 0.6) {
          row.add(l);
          continue;
        }
      }
      rows.add([l]);
    }
    final byId = {for (final c in known) if (c.id.isNotEmpty) c.id: c};
    final out = <TrainRow>[];
    final unmatched = <String>[];
    for (final row in rows) {
      row.sort((a, b) => a.left.compareTo(b.left));
      // The reader sometimes joins cells ("BRENNAN REQUAL PENDING 68033"): split around course numbers and dates.
      final cells = <String>[];
      for (final l in row) {
        var t = l.text.trim();
        while (t.isNotEmpty) {
          final m = RegExp(r'(\d{4}\s*[-/.]\s*\d{1,2}\s*[-/.]\s*\d{1,2})|(?<![\d-])\b\d{3,7}\b(?![-/.]\d)').firstMatch(t);
          if (m == null) {
            cells.add(t);
            break;
          }
          final before = t.substring(0, m.start).trim();
          if (before.isNotEmpty) cells.add(before);
          cells.add(m[0]!);
          t = t.substring(m.end).trim();
        }
      }
      final lower = cells.join(' ').toLowerCase();
      if (lower.contains('name') && (lower.contains('due') || lower.contains('status'))) continue; // the headings
      var name = '', id = '', due = '', status = '';
      final course = <String>[];
      for (final c in cells) {
        final d = _dateIn.firstMatch(c);
        if (d != null && due.isEmpty) {
          due = date('${d[1]}-${d[2]}-${d[3]}');
          final rest = c.replaceFirst(d[0]!, '').trim();
          if (rest.isEmpty) continue;
        }
        if (_number.hasMatch(c) && id.isEmpty) {
          id = c;
          continue;
        }
        if (_theirStatus(c)) continue;
        final ours = TrainingImport.status(c);
        if (ours.isNotEmpty && c.split(' ').length <= 2) {
          status = ours;
          continue;
        }
        if (d != null) continue;
        // Before the course number: the name (and anything stuck to their status). After it: the course.
        if (id.isEmpty && course.isEmpty) {
          final n = c.replaceAll(RegExp(r'\s*RE-?QUAL\s+PENDING.*$', caseSensitive: false), '').trim();
          if (n.isNotEmpty) name = name.isEmpty ? n : '$name $n';
        } else {
          course.add(c);
        }
      }
      if (name.isEmpty && id.isEmpty && course.isEmpty) continue;
      var c = course.join(' ').trim();
      final k = byId[id];
      if (k != null) c = k.name;
      var who = crewName(name, crew);
      if (who.isEmpty && name.isNotEmpty) {
        who = titleCase(name);
        if (!unmatched.contains(who)) unmatched.add(who);
      }
      out.add(TrainRow()
        ..name = who
        ..courseId = id
        ..course = c
        ..due = due
        ..status = status);
    }
    return TrainingPaste(out, unmatched);
  }
}
