import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:dailyworklog/data/forms.dart' show FormLine;
import 'package:dailyworklog/data/models.dart';
import 'package:dailyworklog/data/store.dart';
import 'package:dailyworklog/data/training_import.dart';
import 'package:dailyworklog/export/report_pdf.dart';
import 'package:dailyworklog/export/report_xlsx.dart';
import 'package:dailyworklog/export/training_xlsx.dart';
import 'package:dailyworklog/screens/day_sheet_screen.dart';
import 'package:dailyworklog/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Rows as copied from the training list in Excel (tabs between cells).
const pasted = 'Name\tStatus\tCourse ID\tcoures\tDue Date\tnew status\n'
    'BRENNAN\tREQUAL PENDING\t68033\tGET ANNUAL REFRESHER - CBT\t2026-11-27\t\n'
    'BRENNAN\tREQUAL PENDING\t6742\tORANGE BADGE REQUAL/REFRESHER - CBT\t2026-12-18\tCompleted\n'
    'HAMILTON\tREQUAL PENDING\t65407\tFME WORKER/MONITOR REQUAL - CBT\t2027-02-06\tin progress\n'
    'HOEFNAGELS VAN DAMME\tREQUAL PENDING\t6742\tORANGE BADGE REQUAL/REFRESHER - CBT\t2026-12-18\t\n';

void main() {
  test('paste from the training list: columns by heading, surnames matched to the crew', () {
    final read = TrainingImport.parse(pasted, ['Dan Brennan', 'Sam Hamilton', 'Joe Hamilton-Smith']);
    expect(read.rows.length, 4);
    final r = read.rows.first;
    expect(r.name, 'Dan Brennan');
    expect(r.courseId, '68033');
    expect(r.course, 'GET ANNUAL REFRESHER - CBT');
    expect(r.due, '2026-11-27');
    expect(r.status, '');
    expect(read.rows[1].status, Training.completed);
    expect(read.rows[2].name, 'Sam Hamilton');
    expect(read.rows[2].status, Training.inProgress);
    expect(read.rows[3].name, 'Hoefnagels Van Damme');
    expect(read.unmatched, ['Hoefnagels Van Damme']);
    // No headings: the list's own column order.
    final bare = TrainingImport.parse('LUKON\tREQUAL PENDING\t69654\tWORKING AT HEIGHTS - REQUALIFICATION\t2026-12-18', []);
    expect(bare.rows.single.courseId, '69654');
    expect(bare.rows.single.due, '2026-12-18');
    expect(TrainingImport.date('12/18/2026'), '2026-12-18');
    expect(TrainingImport.date('18/12/2026'), '2026-12-18');
  });

  test('merge: same person and course is updated, new ones added; sort keeps a person together', () {
    final t = Training()..rows = [TrainRow()..name = 'Dan Brennan', TrainRow()..name = 'Zed Young'];
    final read = TrainingImport.parse(pasted, ['Dan Brennan', 'Sam Hamilton']);
    final (added, updated) = TrainingImport.merge(t, read.rows);
    expect((added, updated), (4, 0));
    expect(t.rows.where((r) => r.course.isEmpty), isEmpty); // the blank starter rows went
    final again = TrainingImport.merge(t, TrainingImport.parse(pasted, ['Dan Brennan', 'Sam Hamilton']).rows);
    expect(again, (0, 4));
    t.rows.add(TrainRow()..name = 'Dan Brennan'..course = 'A FIRST COURSE');
    t.sortByName();
    expect(t.rows.map((r) => r.name).take(3), ['Dan Brennan', 'Dan Brennan', 'Dan Brennan']);
    expect(t.rows.first.course, 'A FIRST COURSE');
    expect(t.summary(), 'Completed 1 · In progress 1 · Not completed 3');
  });

  test('due dates: overdue and due soon, not when completed', () {
    final r = TrainRow()..due = '2026-11-27';
    expect(r.overdue('2026-11-30'), true);
    expect(r.dueSoon('2026-11-20'), true);
    expect(r.dueSoon('2026-10-01'), false);
    r.status = Training.completed;
    expect(r.overdue('2026-11-30'), false);
    // Failed needs resetting: still overdue, shaded red; completed green.
    r.status = Training.failed;
    expect(r.overdue('2026-11-30'), true);
    expect(Training.shade(Training.failed), 0xFFFDECEC);
    expect(Training.shade(Training.completed), 0xFFE3F6EA);
    expect(Training.shade(Training.inProgress), isNull);
    expect(TrainingImport.status('FAILED'), Training.failed);
    expect(TrainRow.fromJson({'status': 'Failed'}).status, Training.failed);
  });

  test('each day keeps its own training, copied from the day before; saved and exported', () async {
    final p = Project()..crew = ['Dan Brennan'];
    final mon = DailyLog()..date = '2026-11-30';
    p.logs.add(mon);
    p.startSheets(mon);
    mon.training!
      ..include = true
      ..rows = [TrainRow()..name = 'Dan Brennan'..courseId = '68033'..course = 'GET ANNUAL REFRESHER - CBT'..due = '2026-11-27'];
    final tue = DailyLog()..date = '2026-12-01';
    p.logs.add(tue);
    p.startSheets(tue);
    expect(tue.training!.rows.single.courseId, '68033');
    tue.training!.rows.single.status = Training.completed;
    expect(mon.training!.rows.single.status, '');
    p.rememberCourse(TrainCourse('69654', 'WORKING AT HEIGHTS - REQUALIFICATION'));
    expect(p.allCourses().map((c) => c.id), ['68033', '69654']);
    final back = Project.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(back.logs[1].training!.rows.single.status, Training.completed);
    expect(back.courses.single.name, 'WORKING AT HEIGHTS - REQUALIFICATION');
    p.renamePerson('Dan Brennan', 'Daniel Brennan');
    expect(mon.training!.rows.single.name, 'Daniel Brennan');

    final day = p.forDay(mon);
    // No status yet: not tracked, so not in the file.
    var zip = ZipDecoder().decodeBytes(TrainingXlsx.write(day, mon.date, 'Tanner', 0));
    var sheet = utf8.decode(zip.files.firstWhere((f) => f.name == 'xl/worksheets/sheet1.xml').content);
    expect(sheet, isNot(contains('GET ANNUAL REFRESHER - CBT')));
    mon.training!.rows.single.status = Training.inProgress;
    zip = ZipDecoder().decodeBytes(TrainingXlsx.write(p.forDay(mon), mon.date, 'Tanner', 0));
    sheet = utf8.decode(zip.files.firstWhere((f) => f.name == 'xl/worksheets/sheet1.xml').content);
    expect(sheet, contains('GET ANNUAL REFRESHER - CBT'));
    expect(sheet, contains('In progress'));
    expect(sheet, isNot(contains('Not completed')));
    final pdf = await ReportPdf.writeTraining(day, mon.date, 'Tanner', 0);
    expect(pdf.length, greaterThan(1000));
  });

  testWidgets("the day's Training sheet: columns, a course from the list, Paste from Excel", (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('training');
    late Store store;
    await tester.runAsync(() async => store = await Store.open(dir));
    final p = Project()
      ..name = 'B44'
      ..crew = ['Dan Brennan', 'Sam Hamilton'];
    final l = DailyLog()..date = '2026-11-30';
    p.logs.add(l);
    p.startSheets(l);
    store.projects.add(p);
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: DaySheetScreen(projectId: p.id, logId: l.id, training: true)));
    await tester.pumpAndSettle();
    // Empty boxes show their own name (no labels beside them).
    for (final h in ['Course #', 'Course', 'Due date', 'Status']) {
      expect(find.text(h), findsWidgets);
    }
    expect(l.training!.rows.map((r) => r.name), ['Dan Brennan', 'Sam Hamilton']);
    await tester.tap(find.text('Paste from Excel'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, pasted);
    await tester.tap(find.text('Add rows'));
    await tester.pumpAndSettle();
    expect(l.training!.rows.length, 4);
    expect(find.textContaining('4 rows added'), findsOneWidget);
    expect(p.allCourses().length, 3);
    await tester.pump(const Duration(seconds: 5));
  });

  test('a photo of the training list: rows by height, columns left to right, known courses by number', () {
    FormLine cell(String t, double left, double top) => FormLine(t, left: left, top: top, right: left + 0.1, bottom: top + 0.02);
    final lines = [
      cell('Name', 0.05, 0.05), cell('Status', 0.2, 0.05), cell('Course I', 0.3, 0.05), cell('coures', 0.5, 0.05),
      cell('Due Date', 0.75, 0.05), cell('new status', 0.88, 0.05),
      // Cells read separately.
      cell('BRENNAN', 0.05, 0.10), cell('REQUAL PENDING', 0.2, 0.101), cell('68033', 0.3, 0.10),
      cell('GET ANNUAL REFRESHER - CBT', 0.5, 0.102), cell('2026-11-27', 0.75, 0.10),
      // Joined by the reader, with a misread course name.
      cell('HAMILTON REQUAL PENDING 6742', 0.05, 0.15), cell('ORANGE BADGE REQUAI/REFRESHER - CBT', 0.5, 0.151),
      cell('2026-12-18', 0.75, 0.15), cell('Completed', 0.88, 0.15),
      cell('HOEFNAGELS VAN DAMME', 0.05, 0.20), cell('REQUAL PENDING', 0.2, 0.2), cell('72332', 0.3, 0.2),
      cell('RESPIRATOR - GENTEX PUREFLO EMS+ PAPR - PROOF OF PRACTICE-CBT', 0.5, 0.2), cell('2027-02-06', 0.75, 0.2),
    ];
    final known = [TrainCourse('6742', 'ORANGE BADGE REQUAL/REFRESHER - CBT')];
    final read = TrainingImport.fromLines(lines, ['Dan Brennan', 'Sam Hamilton'], known);
    expect(read.rows.length, 3);
    expect(read.rows[0].name, 'Dan Brennan');
    expect(read.rows[0].courseId, '68033');
    expect(read.rows[0].course, 'GET ANNUAL REFRESHER - CBT');
    expect(read.rows[0].due, '2026-11-27');
    expect(read.rows[1].name, 'Sam Hamilton');
    expect(read.rows[1].courseId, '6742');
    expect(read.rows[1].course, 'ORANGE BADGE REQUAL/REFRESHER - CBT'); // fixed from the known list
    expect(read.rows[1].status, Training.completed);
    expect(read.rows[2].name, 'Hoefnagels Van Damme');
    expect(read.rows[2].courseId, '72332');
    expect(read.unmatched, ['Hoefnagels Van Damme']);
  });

  test('the built-in course list', () {
    final list = TrainingImport.courseList('# number | course\n68033 | GET ANNUAL REFRESHER - CBT\nWORKING AT HEIGHTS\n');
    expect(list.map((c) => '${c.id}/${c.name}'), ['68033/GET ANNUAL REFRESHER - CBT', '/WORKING AT HEIGHTS']);
    Project.builtInCourses = list;
    final p = Project()..courses = [TrainCourse('', 'GET ANNUAL REFRESHER - CBT'), TrainCourse('1', 'ZED')];
    expect(p.allCourses().map((c) => '${c.id}/${c.name}'), ['68033/GET ANNUAL REFRESHER - CBT', '/WORKING AT HEIGHTS', '1/ZED']);
    Project.builtInCourses = [];
  });

  test('sort by status, and reports list only courses with progress', () {
    final t = Training()
      ..include = true
      ..rows = [
        TrainRow()..name = 'Zed'..course = 'A',
        TrainRow()..name = 'Bo'..course = 'B'..status = Training.inProgress,
        TrainRow()..name = 'Cy'..course = 'C'..status = Training.failed,
        TrainRow()..name = 'Al'..course = 'D'..status = Training.completed,
        TrainRow()..name = 'Al'..course = 'E',
        TrainRow()..name = 'Ann'..course = 'F'..status = Training.completed,
      ];
    t.sortByStatus();
    expect(t.rows.map((r) => r.name), ['Al', 'Ann', 'Cy', 'Bo', 'Al', 'Zed']);
    expect(t.reported().map((r) => r.course), ['D', 'F', 'C', 'B']);
    expect(t.reportSummary(), 'Completed 2 · In progress 1 · Failed 1');

    // The daily Excel report: only those rows.
    final p = Project();
    final l = DailyLog()..date = '2026-11-30';
    p.logs.add(l);
    l.training = t;
    final zip = ZipDecoder().decodeBytes(ReportXlsx.write(p.forDay(l), l, 'Tanner', 0));
    final sheet = utf8.decode(zip.files.firstWhere((f) => f.name == 'xl/worksheets/sheet1.xml').content);
    expect(sheet, contains('Completed 2 · In progress 1 · Failed 1'));
    expect(sheet, isNot(contains('Not completed')));
    expect(sheet, isNot(contains('>Zed<')));
  });

  test('the status remembers when it was set, and courses can be taken out of the list', () {
    final r = TrainRow()..course = 'FIRST AID';
    r.setStatus(Training.completed, DateTime(2026, 11, 30, 19, 12));
    expect(r.statusAt, '2026-11-30T19:12');
    expect(r.statusWhenText(), 'Nov 30, 2026 7:12 PM');
    r.setStatus(Training.completed, DateTime(2026, 12, 1, 8, 0));
    expect(r.statusAt, '2026-11-30T19:12'); // same status: unchanged
    expect(TrainRow.fromJson(r.toJson()).statusAt, '2026-11-30T19:12');
    r.setStatus('');
    expect(r.statusAt, '');
    expect(r.statusWhenText(), '');

    final p = Project()..courses = [TrainCourse('123', 'FIRST AID'), TrainCourse('456', 'CPR')];
    p.removeCourseId('FIRST AID');
    expect(p.allCourses().map((c) => '${c.id} ${c.name}'), ['456 CPR', ' FIRST AID']);
    p.removeCourse('CPR');
    expect(p.allCourses().map((c) => c.name), ['FIRST AID']);
    final back = Project.fromJson(p.toJson());
    expect(back.allCourses().map((c) => c.name), ['FIRST AID']);
    expect(back.allCourses().single.id, '');
    back.rememberCourse(TrainCourse('456', 'CPR'));
    expect(back.allCourses().map((c) => '${c.id} ${c.name}'), ['456 CPR', ' FIRST AID']);
  });
}
