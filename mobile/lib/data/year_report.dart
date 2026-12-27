// The Yearly Report tab: a project's year (or one month, or one week) worked out from its daily logs. Field completion per day and on
// average, fields carried over or left unfinished, delays, overtime days (from the weekend sheets plus days
// added by hand), attendance (days at full, 80%, 70%, 60%, 50% and below, call-ins, AWOL, days booked off per
// person, missed days by weekday) and each person's training as a grid. A year is broken down by month, a month by
// week and a week by day, with the trends (best and worst) pointed out. Plain Dart, the same rules as the classic app's YearReport.java.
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

/// One day's attendance: how many answered, how many were there, and the call-ins, AWOL and days booked off.
class YearAttendanceDay {
  final String date;
  final int answered, present, calledIn, awol, bookedOff;

  const YearAttendanceDay(
    this.date,
    this.answered,
    this.present, {
    this.calledIn = 0,
    this.awol = 0,
    this.bookedOff = 0,
  });

  int get percent => answered == 0 ? 0 : (present * 100 / answered).round();
}

/// One person's attendance for the year.
class YearPerson {
  final String name;
  int bookedOff = 0, calledIn = 0, awol = 0;

  /// Days missed (No, Called in or AWOL) on each weekday, Monday first.
  final missedByWeekday = List.filled(7, 0);

  YearPerson(this.name);

  int get missed => missedByWeekday.fold(0, (s, n) => s + n);
}

/// Weekday names, Monday first.
const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _monthShort = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

enum PeriodKind { year, month, week }

/// What the report covers: a year, a month, or a week (Monday to Sunday).
class ReportPeriod {
  final PeriodKind kind;
  final DateTime from, to;

  ReportPeriod._(this.kind, this.from, this.to);

  ReportPeriod.year(int year) : this._(PeriodKind.year, DateTime(year), DateTime(year, 12, 31));

  ReportPeriod.month(int year, int month)
    : this._(PeriodKind.month, DateTime(year, month), DateTime(year, month + 1, 0));

  /// The week (Monday to Sunday) that [day] is in.
  factory ReportPeriod.week(DateTime day) {
    final monday = mondayOf(day);
    return ReportPeriod._(PeriodKind.week, monday, DateTime(monday.year, monday.month, monday.day + 6));
  }

  static DateTime mondayOf(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

  int get year => from.year;
  String get fromIso => YearReport.iso(from);
  String get toIso => YearReport.iso(to);
  bool contains(String isoDate) => isoDate.compareTo(fromIso) >= 0 && isoDate.compareTo(toIso) <= 0;

  /// "Dec 7 – 13, 2026", "Dec 28, 2026 – Jan 3, 2027".
  static String weekRange(DateTime a, DateTime b) {
    final left = '${_monthShort[a.month - 1]} ${a.day}';
    if (a.year != b.year) return '$left, ${a.year} – ${_monthShort[b.month - 1]} ${b.day}, ${b.year}';
    if (a.month != b.month) return '$left – ${_monthShort[b.month - 1]} ${b.day}, ${b.year}';
    return '$left – ${b.day}, ${b.year}';
  }

  /// "2026", "December 2026", "Dec 7 – 13, 2026".
  String get name => switch (kind) {
    PeriodKind.year => '$year',
    PeriodKind.month => '${monthNames[from.month - 1]} $year',
    PeriodKind.week => weekRange(from, to),
  };

  /// "Yearly report 2026", "Monthly report December 2026", "Weekly report Dec 7 – 13, 2026".
  String get title => switch (kind) {
    PeriodKind.year => 'Yearly report $name',
    PeriodKind.month => 'Monthly report $name',
    PeriodKind.week => 'Weekly report $name',
  };

  /// What the breakdown is called and what one part of it is.
  String get breakdownTitle => switch (kind) {
    PeriodKind.year => 'By month',
    PeriodKind.month => 'By week',
    PeriodKind.week => 'By day',
  };
  String get partWord => switch (kind) {
    PeriodKind.year => 'Month',
    PeriodKind.month => 'Week',
    PeriodKind.week => 'Day',
  };

  /// The parts of the period, in order: months of the year, weeks (Monday start) touching the month, days of the week.
  List<(String, DateTime, DateTime)> parts() {
    switch (kind) {
      case PeriodKind.year:
        return [for (var m = 1; m <= 12; m++) (monthNames[m - 1], DateTime(year, m), DateTime(year, m + 1, 0))];
      case PeriodKind.month:
        final out = <(String, DateTime, DateTime)>[];
        for (var d = mondayOf(from); !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 7)) {
          final a = d.isBefore(from) ? from : d;
          final e = DateTime(d.year, d.month, d.day + 6);
          final b = e.isAfter(to) ? to : e;
          out.add(('Week of ${_monthShort[a.month - 1]} ${a.day}', a, b)); // a week cut by the month starts on the 1st
        }
        return out;
      case PeriodKind.week:
        return [
          for (var i = 0; i < 7; i++)
            (
              '${weekdayShort[i]} ${_monthShort[DateTime(from.year, from.month, from.day + i).month - 1]} '
                  '${DateTime(from.year, from.month, from.day + i).day}',
              DateTime(from.year, from.month, from.day + i),
              DateTime(from.year, from.month, from.day + i),
            ),
        ];
    }
  }
}

/// Totals shared by the whole report and each part of the breakdown.
mixin PeriodTotals {
  List<YearDay> get days;
  List<YearOvertime> get overtime;
  List<YearAttendanceDay> get attendance;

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

  /// The average of each day's attendance percent, or null when attendance wasn't taken.
  int? get averageAttendance {
    if (attendance.isEmpty) return null;
    return (attendance.fold<double>(0, (s, d) => s + d.present * 100 / d.answered) / attendance.length).round();
  }

  int get calledIn => attendance.fold(0, (s, d) => s + d.calledIn);
  int get awol => attendance.fold(0, (s, d) => s + d.awol);
  int get bookedOff => attendance.fold(0, (s, d) => s + d.bookedOff);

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

  bool get isEmpty => days.isEmpty && overtime.isEmpty && attendance.isEmpty;
}

/// One part of the breakdown: a month of the year, a week of the month or a day of the week.
class PeriodPart with PeriodTotals {
  final String label;
  @override
  final List<YearDay> days;
  @override
  final List<YearOvertime> overtime;
  @override
  final List<YearAttendanceDay> attendance;

  PeriodPart(this.label, this.days, this.overtime, this.attendance);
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

class YearReport with PeriodTotals {
  /// Answers that count as being there.
  static const presentStatuses = {'Yes', 'Late', 'Left early', 'Step up'};

  /// Answers that count as a day booked off.
  static const bookedOffStatuses = {'Vacation', 'Off'};

  /// Answers that count as a missed day (booked off doesn't).
  static const missedStatuses = {'No', 'Called in', 'AWOL'};

  final Project project;
  final ReportPeriod period;
  @override
  final List<YearDay> days;
  @override
  final List<YearOvertime> overtime;
  @override
  final List<YearAttendanceDay> attendance;
  final List<YearPerson> people;

  /// Training grid: people (rows), courses (columns, "68033 GET ANNUAL REFRESHER"), and each cell's row.
  final List<String> trainingPeople;
  final List<String> trainingCourses;
  final Map<String, Map<String, TrainRow>> training;

  YearReport._(
    this.project,
    this.period,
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

  int get year => period.year;

  /// The weeks (their Mondays) of [year] that have daily logs, newest first.
  static List<DateTime> weeks(Project p, int year) {
    final out = <String, DateTime>{};
    for (final l in p.logs) {
      final d = DateTime.tryParse(l.date);
      if (d == null) continue;
      final m = ReportPeriod.mondayOf(d);
      if (m.year == year || DateTime(m.year, m.month, m.day + 6).year == year) out[iso(m)] = m;
    }
    return out.values.toList()..sort((a, b) => b.compareTo(a));
  }

  static YearReport of(Project p, int year) => forPeriod(p, ReportPeriod.year(year));

  static YearReport forPeriod(Project p, ReportPeriod period) {
    final sorted = [...p.logs]..sort((a, b) => a.date.compareTo(b.date));
    final logs = sorted.where((l) => period.contains(l.date)).toList();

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
    // The sheet is filled in on weekdays before the weekend, so look at every log, not only those in the period.
    final weekends = <String, Overtime>{};
    for (final l in sorted) {
      final ot = l.overtime;
      if (ot != null && ot.weekOf.isNotEmpty) weekends[ot.weekOf] = ot;
    }
    final overtime = <YearOvertime>[];
    for (final e in weekends.entries) {
      final friday = DateTime.tryParse(e.key);
      if (friday == null) continue;
      for (var d = 0; d < 3; d++) {
        final day = friday.add(Duration(days: d));
        if (!period.contains(iso(day))) continue;
        final n = e.value.filled().where((r) => r.confirmed == Overtime.yes && r.day(d) == Overtime.yes).length;
        if (n > 0) overtime.add(YearOvertime(iso(day), n));
      }
    }
    for (final x in p.year.extraOvertime) {
      if (period.contains(x.date)) overtime.add(YearOvertime(x.date, x.people, byHand: true, note: x.note));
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
      final ss = [for (final r in answered) Attendance.renamed(r.status)];
      attendance.add(
        YearAttendanceDay(
          l.date,
          answered.length,
          ss.where(presentStatuses.contains).length,
          calledIn: ss.where((s) => s == 'Called in').length,
          awol: ss.where((s) => s == 'AWOL').length,
          bookedOff: ss.where(bookedOffStatuses.contains).length,
        ),
      );
      final weekday = (DateTime.tryParse(l.date)?.weekday ?? 1) - 1;
      for (final r in answered) {
        final s = Attendance.renamed(r.status);
        final who = people.putIfAbsent(r.name, () => YearPerson(r.name));
        if (bookedOffStatuses.contains(s)) who.bookedOff++;
        if (s == 'Called in') who.calledIn++;
        if (s == 'AWOL') who.awol++;
        if (missedStatuses.contains(s)) who.missedByWeekday[weekday]++;
      }
    }
    final peopleList = people.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    // ----- training: each person's latest status for each course in the period -----
    // A status keeps the date it was set, and later days' sheets carry it, so go by that date.
    final grid = <String, Map<String, TrainRow>>{};
    final courses = <String>{};
    for (final l in sorted) {
      final tr = l.training;
      if (tr == null) continue;
      for (final r in tr.rows) {
        if (r.name.trim().isEmpty || r.status.isEmpty) continue;
        if (r.course.trim().isEmpty && r.courseId.trim().isEmpty) continue;
        final setOn = r.statusAt.length >= 10 ? r.statusAt.substring(0, 10) : l.date;
        if (!period.contains(setOn)) continue;
        final course = courseLabel(r);
        courses.add(course);
        final row = grid.putIfAbsent(r.name.trim(), () => {});
        final had = row[course];
        if (had == null || r.statusAt.compareTo(had.statusAt) >= 0) row[course] = r;
      }
    }
    final trainingPeople = grid.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final trainingCourses = courses.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return YearReport._(p, period, days, overtime, attendance, peopleList, trainingPeople, trainingCourses, grid);
  }

  /// "68033 GET ANNUAL REFRESHER - CBT", or whichever of the two is filled in.
  static String courseLabel(TrainRow r) => [r.courseId.trim(), r.course.trim()].where((s) => s.isNotEmpty).join(' ');

  static String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ----- breakdown and trends -----

  /// The period split up: months of a year, weeks of a month, days of a week. Months still to come are left out.
  List<PeriodPart> breakdown([DateTime? now]) {
    final today = iso(now ?? DateTime.now());
    return [
      for (final (label, a, b) in period.parts())
        if (period.kind != PeriodKind.year || iso(a).compareTo(today) <= 0)
          () {
            bool inPart(String d) => d.compareTo(iso(a)) >= 0 && d.compareTo(iso(b)) <= 0;
            return PeriodPart(
              label,
              days.where((d) => inPart(d.date)).toList(),
              overtime.where((o) => inPart(o.date)).toList(),
              attendance.where((d) => inPart(d.date)).toList(),
            );
          }(),
    ];
  }

  /// Missed days (No, Called in, AWOL) on each weekday for everyone, Monday first.
  List<int> get missedByWeekday => [for (var i = 0; i < 7; i++) people.fold(0, (s, p) => s + p.missedByWeekday[i])];

  /// The weekdays to show in the missed-days table: Monday to Friday, and Saturday or Sunday if anyone missed one.
  List<int> get missedWeekdaysShown {
    final m = missedByWeekday;
    return [0, 1, 2, 3, 4, if (m[5] > 0) 5, if (m[6] > 0) 6];
  }

  /// The best and worst parts and the most-missed weekday, in plain words.
  List<String> trends([DateTime? now]) {
    final parts = breakdown(now);
    final word = period.partWord.toLowerCase();
    final out = <String>[];
    void bestWorst(String what, int? Function(PeriodPart) f) {
      final have = [
        for (final x in parts)
          if (f(x) != null) x,
      ];
      if (have.length < 2) return;
      have.sort((a, b) => f(b)!.compareTo(f(a)!));
      if (f(have.first) == f(have.last)) return;
      out.add('Best $word for $what: ${have.first.label} (${f(have.first)}%)');
      out.add('Lowest $word for $what: ${have.last.label} (${f(have.last)}%)');
    }

    bestWorst('field completion', (x) => x.averageCompletion);
    bestWorst('attendance', (x) => x.averageAttendance);
    final absent = [
      for (final x in parts)
        if (x.calledIn + x.awol > 0) x,
    ]..sort((a, b) => (b.calledIn + b.awol).compareTo(a.calledIn + a.awol));
    if (absent.isNotEmpty && parts.length > 1) {
      final x = absent.first;
      out.add('Most call-ins and AWOL: ${x.label} (${x.calledIn + x.awol})');
    }
    final delayed = [
      for (final x in parts)
        if (x.delays > 0) x,
    ]..sort((a, b) => b.delays.compareTo(a.delays));
    if (delayed.isNotEmpty && parts.length > 1) {
      out.add('Most delays: ${delayed.first.label} (${delayed.first.delays})');
    }
    final miss = missedByWeekday;
    final total = miss.fold(0, (s, n) => s + n);
    if (total > 0 && period.kind != PeriodKind.week) {
      var top = 0;
      for (var i = 1; i < 7; i++) {
        if (miss[i] > miss[top]) top = i;
      }
      out.add('Most missed day of the week: ${weekdayNames[top]} (${miss[top]} of $total missed days)');
      YearPerson? who;
      var whoDay = 0;
      for (final p in people) {
        for (var i = 0; i < 7; i++) {
          if (who == null || p.missedByWeekday[i] > who.missedByWeekday[whoDay]) {
            who = p;
            whoDay = i;
          }
        }
      }
      if (who != null && who.missedByWeekday[whoDay] >= 2) {
        out.add('${who.name} missed ${who.missedByWeekday[whoDay]} ${weekdayNames[whoDay]}s');
      }
    }
    return out;
  }

  /// What a training cell says: "Completed Mar 4" (or just the status when there's no date).
  static String trainingCell(TrainRow? r) {
    if (r == null) return '';
    final w = r.statusWhen();
    return w == null ? r.status : '${r.status} ${w.$1}';
  }
}
