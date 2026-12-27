import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:dailyworklog/export/report_pdf.dart';
import 'package:dailyworklog/export/year_xlsx.dart';
import 'package:xml/xml.dart';

import 'package:dailyworklog/data/models.dart';
import 'package:dailyworklog/data/year_report.dart';
import 'package:flutter_test/flutter_test.dart';

DailyLog day(String date, {int done = 0, int open = 0, int carried = 0}) {
  final l = DailyLog()..date = date;
  for (var i = 0; i < done; i++) {
    l.tasks.add(Task()
      ..title = 'Done $i'
      ..done = true);
  }
  for (var i = 0; i < open; i++) {
    l.tasks.add(Task()
      ..title = 'Open $i'
      ..nextShift = i < carried);
  }
  return l;
}

Attendance att(List<List<String>> rows) =>
    Attendance()..rows = [for (final r in rows) AttRow()..name = r[0]..status = r[1]];

void main() {
  test('field completion, carry over, unfinished and delays', () {
    final p = Project();
    final a = day('2026-03-02', done: 3, open: 1, carried: 1); // 75%
    final b = day('2026-03-03', done: 1, open: 1); // 50%
    final c = day('2026-03-04'); // no fields: left out of the average
    final old = day('2025-12-30', done: 1);
    // The same delay on two days (carried over) counts once; a new delay counts again.
    a.tasks.add(Task()
      ..title = 'Crane lift'
      ..delayed = true
      ..delayedAt = 1000);
    b.tasks.add(Task()
      ..title = 'Crane lift'
      ..delayed = true
      ..delayedAt = 1000);
    b.tasks.add(Task()
      ..title = 'Scaffold'
      ..delayed = true
      ..delayedAt = 2000);
    p.logs.addAll([b, a, c, old]);
    final r = YearReport.of(p, 2026);
    expect(r.days.map((d) => d.date), ['2026-03-02', '2026-03-03', '2026-03-04']);
    expect(r.days.map((d) => d.percent), [60, 25, null]); // the delayed fields are open fields too
    expect(r.averageCompletion, 43);
    expect(r.carried, 1);
    expect(r.delays, 2);
    expect(r.unfinished, 2 + 3);
    expect(YearReport.years(p), [2026, 2025]);
    expect(YearReport.years(Project(), DateTime(2027)), [2027]);
  });

  test('overtime from the weekend sheets plus days added by hand', () {
    final p = Project();
    final l1 = day('2026-01-07'), l2 = day('2026-01-08');
    // Friday Jan 9: the last sheet of the weekend counts.
    l1.overtime = Overtime()
      ..weekOf = '2026-01-09'
      ..rows = [OtRow()..name = 'Al'..fri = 'Yes'..confirmed = 'Yes'];
    l2.overtime = Overtime()
      ..weekOf = '2026-01-09'
      ..rows = [
        OtRow()..name = 'Al'..fri = 'Yes'..sat = 'Yes'..confirmed = 'Yes',
        OtRow()..name = 'Bo'..fri = 'Yes'..confirmed = 'Yes',
        OtRow()..name = 'Cy'..fri = 'Yes'..sun = 'Yes'..confirmed = 'No',
      ];
    p.logs.addAll([l1, l2]);
    p.year.extraOvertime.add(OvertimeDay()..date = '2026-02-14'..people = 6..note = 'Shutdown');
    p.year.extraOvertime.add(OvertimeDay()..date = '2025-02-14'..people = 2);
    final r = YearReport.of(p, 2026);
    expect(r.overtime.map((o) => '${o.date} ${o.people}${o.byHand ? ' by hand' : ''}'),
        ['2026-01-09 2', '2026-01-10 1', '2026-02-14 6 by hand']);
    expect(r.overtimeDays, 3);
    expect(r.overtimePeopleDays, 9);
  });

  test('attendance groups, call-ins, AWOL and days booked off per person', () {
    final p = Project();
    final days = [
      att([['Al', 'Yes'], ['Bo', 'Late'], ['Cy', 'Step up'], ['Di', 'Left early'], ['Ed', '']]), // 100%
      att([['Al', 'Yes'], ['Bo', 'Yes'], ['Cy', 'Yes'], ['Di', 'Yes'], ['Ed', 'Vacation']]), // 80%
      att([['Al', 'Yes'], ['Bo', 'Yes'], ['Cy', 'Called in'], ['Di', 'Yes'], ['Ed', 'Yes'], ['Fi', 'Yes'],
        ['Gu', 'Off'], ['Hu', 'Yes'], ['Io', 'Yes'], ['Jo', 'AWOL']]), // 70%
      att([['Al', 'AWOL'], ['Bo', 'Off']]), // 0%
      att([['Al', '']]), // nobody answered: not counted
    ];
    for (var i = 0; i < days.length; i++) {
      p.logs.add(day('2026-04-0${i + 1}')..attendance = days[i]);
    }
    final r = YearReport.of(p, 2026);
    expect(r.attendance.length, 4);
    expect(r.bandCounts, [1, 1, 1, 0, 0, 1]);
    expect(r.calledIn, 1);
    expect(r.awol, 2);
    final byName = {for (final x in r.people) x.name: x};
    expect(byName['Ed']!.bookedOff, 1);
    expect(byName['Bo']!.bookedOff, 1);
    expect(byName['Al']!.awol, 1);
    expect(r.bookedOff, 3);
  });

  test('training grid: each person, each course, the latest status this year', () {
    final p = Project();
    TrainRow row(String name, String id, String course, String status, String at) => TrainRow()
      ..name = name
      ..courseId = id
      ..course = course
      ..status = status
      ..statusAt = at;
    final a = day('2026-05-01')
      ..training = (Training()
        ..rows = [
          row('Sam', '68033', 'GET REFRESHER', 'In progress', '2026-05-01T08:00'),
          row('Ann', '', 'Fall arrest', 'Completed', '2026-04-20T09:00'),
          row('Joe', '6742', 'Orange badge', '', ''),
          row('Old', '1', 'Last year', 'Completed', '2025-11-01T09:00'),
        ]);
    final b = day('2026-05-02')
      ..training = (Training()..rows = [row('Sam', '68033', 'GET REFRESHER', 'Completed', '2026-05-02T10:30')]);
    p.logs.addAll([a, b]);
    final r = YearReport.of(p, 2026);
    expect(r.trainingPeople, ['Ann', 'Sam']);
    expect(r.trainingCourses, ['68033 GET REFRESHER', 'Fall arrest']);
    expect(YearReport.trainingCell(r.training['Sam']!['68033 GET REFRESHER']), 'Completed May 2, 2026');
    expect(r.training['Ann']!['68033 GET REFRESHER'], isNull);
  });

  test('the tab settings are saved with the project, and nothing is written when unchanged', () {
    final p = Project()..name = 'B44';
    expect(p.toJson().containsKey('yearReport'), isFalse);
    p.year
      ..attendance = false
      ..extraOvertime.add(OvertimeDay()..date = '2026-02-14'..people = 6);
    final back = Project.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(back.year.attendance, isFalse);
    expect(back.year.overtime, isTrue);
    expect(back.year.extraOvertime.single.people, 6);
  });

  test('yearly PDF and Excel: sections follow the ticks', () async {
    final p = Project()..name = 'B44';
    final l = day('2026-06-01', done: 2, open: 2, carried: 1)
      ..attendance = att([['Al', 'Yes'], ['Bo', 'Called in']])
      ..training = (Training()
        ..rows = [TrainRow()..name = 'Al'..courseId = '68033'..course = 'GET'..status = 'Completed'..statusAt = '2026-06-01T08:00']);
    p.logs.add(l);
    p.year.extraOvertime.add(OvertimeDay()..date = '2026-06-06'..people = 4);
    p.year.attendance = false;

    final files = {for (final f in ZipDecoder().decodeBytes(YearXlsx.write(p, ReportPeriod.year(2026), 'Tester', 0)).files) f.name: f};
    final wb = utf8.decode(files['xl/workbook.xml']!.content);
    expect(RegExp(r'sheet name="([^"]+)"').allMatches(wb).map((m) => m[1]), ['Summary', 'By month', 'Each day', 'Overtime', 'Training']);
    for (final n in files.keys.where((k) => k.startsWith('xl/worksheets/'))) {
      XmlDocument.parse(utf8.decode(files[n]!.content));
    }
    expect(utf8.decode(files['xl/worksheets/sheet5.xml']!.content), contains('68033 GET'));

    final f = File('${Directory.systemTemp.createTempSync('year').path}/y.pdf')
      ..writeAsBytesSync(await ReportPdf.writeYear(p, ReportPeriod.year(2026), 'Tester', 0));
    ProcessResult out;
    try {
      out = await Process.run('pdftotext', ['-layout', f.path, '-']);
    } catch (_) {
      return; // no pdftotext here
    }
    final text = out.stdout as String;
    expect(text, contains('Yearly report 2026'));
    expect(text, contains('Average completion per day'));
    expect(text, contains('50%'));
    expect(text, contains('Overtime days'));
    expect(text, isNot(contains('Call-ins')));
    expect(text, contains('Completed Jun 1, 2026'));
  });

  test('a month or a week: the period, its breakdown and the trends', () {
    final p = Project();
    // Mon Mar 2 2026 ... Mon Mar 9, Mon Mar 30 (the week runs into April), and a February day.
    p.logs.addAll([
      day('2026-02-16', done: 1, open: 1)..attendance = att([['Al', 'Yes'], ['Bo', 'Yes']]),
      day('2026-03-02', done: 4)..attendance = att([['Al', 'Called in'], ['Bo', 'Yes']]),
      day('2026-03-05', done: 2, open: 2)..attendance = att([['Al', 'Yes'], ['Bo', 'AWOL']]),
      day('2026-03-09', done: 1, open: 3)..attendance = att([['Al', 'No'], ['Bo', 'Vacation']]),
      day('2026-03-30', done: 3, open: 1)..attendance = att([['Al', 'Called in'], ['Bo', 'Yes']]),
      day('2026-04-01', done: 1),
    ]);

    final m = YearReport.forPeriod(p, ReportPeriod.month(2026, 3));
    expect(m.period.title, 'Monthly report March 2026');
    expect(m.days.map((d) => d.date), ['2026-03-02', '2026-03-05', '2026-03-09', '2026-03-30']);
    final weeks = m.breakdown();
    // March 1 is a Sunday: the first week is that one day.
    expect(weeks.map((w) => w.label),
        ['Week of Mar 1', 'Week of Mar 2', 'Week of Mar 9', 'Week of Mar 16', 'Week of Mar 23', 'Week of Mar 30']);
    expect(weeks.map((w) => w.averageCompletion), [null, 75, 25, null, null, 75]); // (100 + 50) / 2, then 25, 75
    expect(weeks.map((w) => w.averageAttendance), [null, 50, 0, null, null, 50]);
    // Al missed two Mondays (Called in, No) and another Monday on Mar 30; Bo was AWOL on a Thursday.
    final al = m.people.firstWhere((x) => x.name == 'Al');
    expect(al.missedByWeekday, [3, 0, 0, 0, 0, 0, 0]);
    expect(m.people.firstWhere((x) => x.name == 'Bo').missedByWeekday, [0, 0, 0, 1, 0, 0, 0]);
    expect(m.missedByWeekday, [3, 0, 0, 1, 0, 0, 0]);
    expect(m.missedWeekdaysShown, [0, 1, 2, 3, 4]);
    expect(m.trends(), [
      'Best week for field completion: Week of Mar 2 (75%)',
      'Lowest week for field completion: Week of Mar 9 (25%)',
      'Best week for attendance: Week of Mar 2 (50%)',
      'Lowest week for attendance: Week of Mar 9 (0%)',
      'Most call-ins and AWOL: Week of Mar 2 (2)',
      'Most missed day of the week: Monday (3 of 4 missed days)',
      'Al missed 3 Mondays',
    ]);

    // The week of Mon Mar 30 runs into April.
    final w = YearReport.forPeriod(p, ReportPeriod.week(DateTime(2026, 4, 1)));
    expect(w.period.title, 'Weekly report Mar 30 – Apr 5, 2026');
    expect(w.days.map((d) => d.date), ['2026-03-30', '2026-04-01']);
    expect(w.breakdown().map((d) => d.label).first, 'Mon Mar 30');
    expect(w.breakdown().length, 7);
    expect(YearReport.weeks(p, 2026).map(YearReport.iso), ['2026-03-30', '2026-03-09', '2026-03-02', '2026-02-16']);

    // The year by month: months still to come are left out.
    final y = YearReport.forPeriod(p, ReportPeriod.year(2026));
    expect(y.breakdown(DateTime(2026, 4, 10)).map((x) => x.label), ['January', 'February', 'March', 'April']);
    expect(y.breakdown(DateTime(2026, 4, 10)).map((x) => x.days.length), [0, 1, 4, 1]);
    expect(y.trends(DateTime(2026, 4, 10)).first, 'Best month for field completion: April (100%)');
  });
}
