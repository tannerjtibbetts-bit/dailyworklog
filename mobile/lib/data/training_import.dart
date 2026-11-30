// Training rows pasted from a spreadsheet (copy the rows in Excel, paste in the app). Understands the
// training list's own headings (Name, Status, Course ID, Course, Due Date, new status) in any order, or
// rows in that order without headings. Surnames like "BRENNAN" are matched to the crew.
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
        if (r.status.isNotEmpty) x.status = r.status;
        updated++;
      } else {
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
}
