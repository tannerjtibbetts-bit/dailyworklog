import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account/account.dart';
import 'share/live_sync.dart';
import 'data/models.dart';
import 'data/store.dart';
import 'data/training_import.dart';
import 'screens/intro_screen.dart';
import 'ui/common.dart';
import 'ui/theme.dart';
import 'ui/platform.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.open();
  Account.enabled = true; // every copy needs an approved account
  Account.onForget = LiveSync.forget;
  // The training courses built into the app (number | course), offered in every project's Course drop-down.
  try {
    Project.builtInCourses = TrainingImport.courseList(await rootBundle.loadString('assets/courses.txt'));
  } catch (_) {}
  runApp(const DailyWorkLogApp());
}

class DailyWorkLogApp extends StatelessWidget {
  const DailyWorkLogApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Daily Work Flow',
    navigatorKey: appNavigator,
    debugShowCheckedModeBanner: false,
    theme: appTheme(),
    // On a computer: everything a bit bigger on a big screen, and the screens use more of the width.
    builder: isDesktop ? (context, child) => DesktopFrame(child: child!) : null,
    home: const IntroScreen(),
  );
}

/// The computer version's frame: zooms the whole app up on a big screen (so it isn't tiny on a laptop or a
/// monitor) and keeps very wide windows to a readable width, centred.
class DesktopFrame extends StatelessWidget {
  final Widget child;
  const DesktopFrame({super.key, required this.child});

  /// How much bigger than the phone layout, from the window's height.
  static double zoomFor(Size s) => (s.height / 760).clamp(1.0, 1.6);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final zoom = zoomFor(box.biggest);
      final w = box.maxWidth / zoom, h = box.maxHeight / zoom;
      final mq = MediaQuery.of(context);
      return ColoredBox(
        color: const Color(0xFF0F1A2B),
        child: FittedBox(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: w,
            height: h,
            child: MediaQuery(
              data: mq.copyWith(size: Size(w, h)),
              child: Center(
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1180), child: child),
              ),
            ),
          ),
        ),
      );
    },
  );
}
