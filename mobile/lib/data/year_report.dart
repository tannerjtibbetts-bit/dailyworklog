// The Yearly Report tab: a project's year worked out from its daily logs. Field completion per day and on
// average, fields carried over or left unfinished, delays, overtime days (from the weekend sheets plus days
// added by hand), attendance (days at full, 80%, 70%, 60%, 50% and below, call-ins, AWOL, days booked off per
// person) and each person's training as a grid. Plain Dart, the same rules as the classic app's YearReport.java.
import 'models.dart';

/// One daily log's numbers.
class YearDay {
  final String date;
  final int done, total, carried, unfinished, delays;

  const YearDay(this.date, this.done, this.total, this.carried, this.unfinished, this.delays);

  /// Percent of the day's fields completed (0 to 100), or null when the day has no fields.
  int? get percent => total == 0 ? null : (done * 100 / total).round();
}

/// A day of overtime: the date and how many people worked it. [byHand] when added on the Yearly Report tab.
class YearOvertime {
  final String date;
  final int people;
  final bool byHand;
  final String note;

  const YearOvertime(this.date, this.people, {this.byHand = false, this.note = ''});
}

/// One day's attendance: how many answered, and how many were there.
class YearAttendanceDay {
  final String date;
  final int answered, present;

  const YearAttendanceDay(this.date, this.answered, this.present);

  int get percent => answered == 0 ? 0 : (present * 100 / answered).round();
}

/// One person's attendance for the year.
class YearPerson {
  final String name;
  int bookedOff = 0, calledIn = 0, awol = 0;

  YearPerson(this.name);
}

/// The attendance groups, in order: label and the lowest percent in it.
const attendanceBands = [
  ('Full attendance (100%)', 100),
  ('80% to 99%', 80),
  ('70% to 79%', 70),
  ('60% to 69%', 60),
  ('50% to 59%', 50),
  ('Under 50%', 0),
];

class YearReport {
  /// Answers that count as being there.
  static const presentStatuses = {'Yes', 'Late', 'Left early', 'Step up'};

  /// Answers that count as a day booked off.
  static const bookedOffStatuses = {'Vacation', 'Off'};

  final Project project;
  final int year;
  final List<YearDay> days;
  final List<YearOvertime> overtime;
  final List<YearAttendanceDay> attendance;
  final List<YearPerson> people;

  /// Training grid: people (rows), courses (columns, "68033 GET ANNUAL REFRESHER"), and each cell's row.
  final List<String> trainingPeople;
  final List<String> trainingCourses;
  final Map<String, Map<String, TrainRow>> training;

  YearReport._(
    this.project,
    this.year,
    this.days,
    this.overtime,
    this.attendance,
    this.people,
    this.trainingPeople,
    this.trainingCourses,
    this.training,
  );

  /// The years that have daily logs, newest first (this year when there are none).
  static List<int> years(Project p, [DateTime? now]) {
    final ys = <int>{for (final l in p.logs) ?int.tryParse(l.date.length >= 4 ? l.date.substring(0, 4) : '')};
    if (ys.isEmpty) ys.add((now ?? DateTime.now()).year);
    return ys.toList()..sort((a, b) => b.compareTo(a));
  }

  static YearReport of(Project p, int year) {
    final prefix = '$year-';
    final logs = p.logs.where((l) => l.date.startsWith(prefix)).toList()..sort((a, b) => a.date.compareTo(b.date));

    // ----- fields -----
    final seenDelays = <String>{};
    final days = <YearDay>[];
    for (final l in logs) {
      var delays = 0;
      for (final t in l.tasks.where((t) => t.delayed)) {
        // A delay carried into the next days keeps when it was marked: count it once.
        final key = t.delayedAt > 0 ? '${t.title.trim().toLowerCase()}@${t.delayedAt}' : '${l.id}/${t.id}';
        if (seenDelays.add(key)) delays++;
      }
      days.add(
        YearDay(
          l.date,
          l.doneCount(),
          l.tasks.length,
          l.tasks.where((t) => t.nextShift).length,
          l.tasks.where((t) => !t.done).length,
          delays,
        ),
      );
    }

    // ----- overtime: each weekend's last sheet, the days confirmed people said Yes to -----
    final weekends = <String, Overtime>{};
    for (final l in logs) {
      final ot = l.overtime;
      if (ot != null && ot.weekOf.isNotEmpty) weekends[ot.weekOf] = ot;
    }
    // A weekend sheet can start in December of the year before.
    for (final l in p.logs.where((l) => l.date.startsWith('${year - 1}-12'))) {
      final ot = l.overtime;
      if (ot != null && ot.weekOf.isNotEmpty) weekends.putIfAbsent(ot.weekOf, () => ot);
    }
    final overtime = <YearOvertime>[];
    for (final e in weekends.entries) {
      final friday = DateTime.tryParse(e.key);
      if (friday == null) continue;
      for (var d = 0; d < 3; d++) {
        final day = friday.add(Duration(days: d));
        if (day.year != year) continue;
        final n = e.value.filled().where((r) => r.confirmed == Overtime.yes && r.day(d) == Overtime.yes).length;
        if (n > 0) overtime.add(YearOvertime(_iso(day), n));
      }
    }
    for (final x in p.year.extraOvertime) {
      if (x.date.startsWith(prefix)) overtime.add(YearOvertime(x.date, x.people, byHand: true, note: x.note));
    }
    overtime.sort((a, b) => a.date.compareTo(b.date));

    // ----- attendance -----
    final attendance = <YearAttendanceDay>[];
    final people = <String, YearPerson>{};
    for (final l in logs) {
      final a = l.attendance;
      if (a == null) continue;
      final answered = a.filled().where((r) => r.status.isNotEmpty).toList();
      if (answered.isEmpty) continue;
      attendance.add(
        YearAttendanceDay(
          l.date,
          answered.length,
          answered.where((r) => presentStatuses.contains(Attendance.renamed(r.status))).length,
        ),
      );
      for (final r in answered) {
        final s = Attendance.renamed(r.status);
        final who = people.putIfAbsent(r.name, () => YearPerson(r.name));
        if (bookedOffStatuses.contains(s)) who.bookedOff++;
        if (s == 'Called in') who.calledIn++;
        if (s == 'AWOL') who.awol++;
      }
    }
    final peopleList = people.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    // ----- training: each person's latest status for each course this year -----
    final grid = <String, Map<String, TrainRow>>{};
    final courses = <String>{};
    for (final l in logs) {
      final tr = l.training;
      if (tr == null) continue;
      for (final r in tr.rows) {
        if (r.name.trim().isEmpty || r.status.isEmpty) continue;
        if (r.course.trim().isEmpty && r.courseId.trim().isEmpty) continue;
        // A status set in another year doesn't belong in this year's report.
        if (r.statusAt.length >= 4 && !r.statusAt.startsWith(prefix)) continue;
        final course = courseLabel(r);
        courses.add(course);
        final row = grid.putIfAbsent(r.name.trim(), () => {});
        final had = row[course];
        if (had == null || r.statusAt.compareTo(had.statusAt) >= 0) row[course] = r;
      }
    }
    final trainingPeople = grid.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final trainingCourses = courses.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return YearReport._(p, year, days, overtime, attendance, peopleList, trainingPeople, trainingCourses, grid);
  }

  /// "68033 GET ANNUAL REFRESHER - CBT", or whichever of the two is filled in.
  static String courseLabel(TrainRow r) => [r.courseId.trim(), r.course.trim()].where((s) => s.isNotEmpty).join(' ');

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ----- totals -----

  List<YearDay> get daysWithFields => days.where((d) => d.total > 0).toList();

  /// The average of each day's completion percent (days with fields only), or null with no such days.
  int? get averageCompletion {
    final d = daysWithFields;
    if (d.isEmpty) return null;
    return (d.fold<double>(0, (s, x) => s + x.done * 100 / x.total) / d.length).round();
  }

  int get fieldsDone => days.fold(0, (s, d) => s + d.done);
  int get fieldsTotal => days.fold(0, (s, d) => s + d.total);
  int get carried => days.fold(0, (s, d) => s + d.carried);
  int get unfinished => days.fold(0, (s, d) => s + d.unfinished);
  int get delays => days.fold(0, (s, d) => s + d.delays);

  int get overtimeDays => overtime.map((o) => o.date).toSet().length;
  int get overtimePeopleDays => overtime.fold(0, (s, o) => s + o.people);

  /// Days in each attendance group, in [attendanceBands] order.
  List<int> get bandCounts {
    final out = List.filled(attendanceBands.length, 0);
    for (final d in attendance) {
      final p = d.percent;
      for (var i = 0; i < attendanceBands.length; i++) {
        if (p >= attendanceBands[i].$2) {
          out[i]++;
          break;
        }
      }
    }
    return out;
  }

  int get calledIn => people.fold(0, (s, p) => s + p.calledIn);
  int get awol => people.fold(0, (s, p) => s + p.awol);
  int get bookedOff => people.fold(0, (s, p) => s + p.bookedOff);

  /// What a training cell says: "Completed Mar 4" (or just the status when there's no date).
  static String trainingCell(TrainRow? r) {
    if (r == null) return '';
    final w = r.statusWhen();
    return w == null ? r.status : '${r.status} ${w.$1}';
  }
}
