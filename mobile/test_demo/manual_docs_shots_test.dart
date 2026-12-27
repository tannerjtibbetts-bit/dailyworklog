// Pictures of the day's Documents for the user manual (assets/manual/day_docs*.png). Not part of the normal
// tests. Run from mobile/:  flutter test test_demo/manual_docs_shots_test.dart --update-goldens
import 'dart:io';

import 'package:dailyworklog/data/models.dart';
import 'package:dailyworklog/data/store.dart';
import 'package:dailyworklog/screens/day_sheet_screen.dart';
import 'package:dailyworklog/screens/log_screen.dart';
import 'package:dailyworklog/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'demo_video_test.dart' show loadFonts, sampleProject;

void main() {
  testWidgets('documents shots', (t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    await loadFonts();
    final dir = Directory.systemTemp.createTempSync('docshots');
    late Store s;
    await t.runAsync(() async => s = await Store.open(dir));
    s.userName = 'Tanner';
    final p = sampleProject();
    s.projects.add(p);
    final l = p.logs.first;
    final at = DateTime.now().copyWith(hour: 9, minute: 14).millisecondsSinceEpoch;
    l.docs.addAll([
      DayDoc()
        ..title = 'Lifting plan'
        ..fileName = 'a.pdf'
        ..kind = DayDoc.pdf
        ..by = 'Tanner'
        ..addedAt = at
        ..report = DayDoc.pages,
      DayDoc()
        ..title = 'Hot work permit'
        ..fileName = 'b.jpg'
        ..kind = DayDoc.photo
        ..by = 'Tanner'
        ..addedAt = at + 1800000
        ..report = DayDoc.file,
      DayDoc()
        ..title = 'Crane inspection'
        ..fileName = 'c.docx'
        ..kind = DayDoc.docx
        ..by = 'Tanner'
        ..addedAt = at + 3600000
        ..report = DayDoc.name,
    ]);
    Future<void> shot(Widget home, String name) async {
      await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme(), home: home));
      await t.pumpAndSettle();
      await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/$name.png'));
    }

    await shot(DaySheetScreen(projectId: p.id, logId: l.id, documents: true), 'day_docs');
    await t.tap(find.text('In the report: Separate file'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/day_docs_choice.png'));
    Navigator.of(t.element(find.text('Kept here only.'))).pop();
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox());
    await shot(LogScreen(projectId: p.id, logId: l.id), 'day_docs_button_top');
    await t.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/day_docs_button.png'));
  });
}
