// Picture of the opening screen with the Daily Work Flow logo, to check by eye. Not part of the normal tests.
import 'package:dailyworklog/screens/intro_screen.dart';
import 'package:dailyworklog/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'demo_video_test.dart' show loadFonts;

void main() {
  testWidgets('intro shot', (t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    await loadFonts();
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme(), home: const IntroScreen()));
    await t.runAsync(() async {
      await precacheImage(const AssetImage('assets/brand/dwf_logo.png'), t.element(find.byType(IntroScreen)));
    });
    await t.pump(const Duration(seconds: 3));
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/intro.png'));
  });
}
