// Pictures of the computer version filling a laptop screen (1536 x 864), to check by eye. Not part of the normal tests.
// Run from mobile/:  flutter test test_demo/desktop_shots_test.dart --update-goldens
import 'dart:io';

import 'package:dailyworklog/data/models.dart';
import 'package:dailyworklog/data/store.dart';
import 'package:dailyworklog/main.dart';
import 'package:dailyworklog/screens/intro_screen.dart';
import 'package:dailyworklog/screens/projects_screen.dart';
import 'package:dailyworklog/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'demo_video_test.dart' show loadFonts;

void main() {
  testWidgets('desktop shots', (t) async {
    t.view.physicalSize = const Size(1536, 864);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await loadFonts();
    Widget app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      builder: (c, child) => DesktopFrame(child: child!),
      home: home,
    );
    await t.pumpWidget(app(const IntroScreen()));
    await t.runAsync(() async {
      await precacheImage(const AssetImage('assets/brand/dwf_logo.png'), t.element(find.byType(IntroScreen)));
    });
    await t.pump(const Duration(seconds: 3));
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/desktop_intro.png'));

    await t.runAsync(() async {
      final s = await Store.open(Directory.systemTemp.createTempSync('deskshots'));
      s.userName = 'T.Tibbetts';
      for (final n in [
        'B44 Tool Readiness And Refurbishment Crew',
        'Plant A Turnaround',
        'Tank Farm Shutdown',
        'Boiler 3',
      ]) {
        s.projects.add(
          Project()
            ..name = n
            ..location = 'Zone 2',
        );
      }
    });
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(app(const ProjectsScreen()));
    await t.pump(const Duration(seconds: 1));
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/desktop_projects.png'));

    await t.tap(find.text('Plant A Turnaround'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/desktop_project.png'));
  });
}
