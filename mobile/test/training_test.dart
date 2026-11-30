import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:dailyworklog/data/models.dart';
import 'package:dailyworklog/data/store.dart';
import 'package:dailyworklog/data/training_import.dart';
import 'package:dailyworklog/export/report_pdf.dart';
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
    final zip = ZipDecoder().decodeBytes(TrainingXlsx.write(day, mon.date, 'Tanner', 0));
    final sheet = utf8.decode(zip.files.firstWhere((f) => f.name == 'xl/worksheets/sheet1.xml').content);
    expect(sheet, contains('GET ANNUAL REFRESHER - CBT'));
    expect(sheet, contains('Not completed'));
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
    for (final h in ['Name', 'Course #', 'Course', 'Due date', 'Status']) {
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
}
