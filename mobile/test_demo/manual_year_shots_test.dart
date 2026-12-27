// Pictures of the Yearly Report tab for the user manual (assets/manual/yearly*.png). Not part of the normal
// tests. Run from mobile/:  flutter test test_demo/manual_year_shots_test.dart --update-goldens
import 'dart:io';
import 'dart:math';

import 'package:dailyworklog/data/models.dart';
import 'package:dailyworklog/data/store.dart';
import 'package:dailyworklog/screens/project_screen.dart';
import 'package:dailyworklog/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'demo_video_test.dart' show loadFonts;

Project yearProject() {
  final rnd = Random(7);
  final crew = ['Sam Maint', 'Joe Fitter', 'Ann Rigger', 'Dan Brennan', 'Lee Lukon'];
  final p = Project()
    ..name = 'Warehouse Expansion'
    ..location = 'Building 2'
    ..crew = crew;
  var d = DateTime(2026, 1, 5);
  var delayAt = 1;
  while (d.isBefore(DateTime(2026, 12, 20))) {
    if (d.weekday <= 5) {
      final l = DailyLog()..date = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final n = 5 + rnd.nextInt(4);
      for (var i = 0; i < n; i++) {
        final done = rnd.nextDouble() < 0.82;
        l.tasks.add(Task()
          ..title = 'Field $i'
          ..done = done
          ..nextShift = !done && rnd.nextBool()
          ..delayed = !done && rnd.nextDouble() < 0.15
          ..delayedAt = delayAt++);
      }
      l.attendance = Attendance()
        ..rows = [
          for (final c in crew)
            AttRow()
              ..name = c
              ..status = (() {
                final x = rnd.nextDouble();
                return x < 0.86 ? 'Yes' : x < 0.92 ? 'Vacation' : x < 0.96 ? 'Called in' : x < 0.985 ? 'Off' : 'AWOL';
              })(),
        ];
      if (d.weekday == 3) {
        final fri = d.add(const Duration(days: 2));
        l.overtime = Overtime()
          ..weekOf = '${fri.year}-${fri.month.toString().padLeft(2, '0')}-${fri.day.toString().padLeft(2, '0')}'
          ..rows = [
            for (final c in crew.take(1 + rnd.nextInt(4)))
              OtRow()
                ..name = c
                ..sat = rnd.nextBool() ? 'Yes' : 'No'
                ..confirmed = 'Yes',
          ];
      }
      if (d.month == 11 && d.day == 2) {
        l.training = Training()
          ..rows = [
            TrainRow()..name = 'Sam Maint'..courseId = '68033'..course = 'GET REFRESHER'..status = 'Completed'..statusAt = '2026-03-04T08:00',
            TrainRow()..name = 'Sam Maint'..courseId = '6742'..course = 'ORANGE BADGE'..status = 'In progress'..statusAt = '2026-11-02T09:00',
            TrainRow()..name = 'Joe Fitter'..courseId = '68033'..course = 'GET REFRESHER'..status = 'Completed'..statusAt = '2026-02-11T10:00',
            TrainRow()..name = 'Ann Rigger'..courseId = '69654'..course = 'WORKING AT HEIGHTS'..status = 'Failed'..statusAt = '2026-10-15T13:00',
            TrainRow()..name = 'Dan Brennan'..courseId = '6742'..course = 'ORANGE BADGE'..status = 'Completed'..statusAt = '2026-09-22T07:30',
          ];
      }
      p.logs.add(l);
    }
    d = d.add(const Duration(days: 1));
  }
  p.year.extraOvertime.add(OvertimeDay()..date = '2026-07-01'..people = 6..note = 'Shutdown');
  return p;
}

void main() {
  testWidgets('yearly shots', (t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    await loadFonts();
    final dir = Directory.systemTemp.createTempSync('yearshots');
    late Store s;
    await t.runAsync(() async => s = await Store.open(dir));
    s.userName = 'Tanner';
    final p = yearProject();
    s.projects.add(p);
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme(), home: ProjectScreen(projectId: p.id)));
    await t.pumpAndSettle();
    for (final tab in ['Checklists', 'Links', 'Contacts', 'Notes', 'Sea Can Movements']) {
      await t.tap(find.text(tab));
      await t.pumpAndSettle();
      await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/tabs_${tab.split(' ').first.toLowerCase()}.png'));
    }
    await t.tap(find.text('Yearly Report'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/yearly.png'));
    final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
    Future<void> shoot(String text, String name, {double up = 0}) async {
      await t.scrollUntilVisible(find.text(text), 400, scrollable: list);
      await t.pumpAndSettle();
      // Put the text near the top of the screen.
      final y = t.getTopLeft(find.text(text)).dy;
      await t.drag(list, Offset(0, -(y - 300 / 2.75 - up)));
      await t.pumpAndSettle();
      await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/$name.png'));
    }

    await shoot('By month', 'yearly_months', up: 300);
    await shoot('Days missed by weekday', 'yearly_attendance', up: 300);
    await shoot('Training', 'yearly_training');
    await t.drag(list, const Offset(0, 20000));
    await t.pumpAndSettle();
    await t.tap(find.text('Month').first);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/yearly_month.png'));
  });
}
