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
        // On a computer the window can be wide: keep the screens at a comfortable width, centred.
        builder: isDesktop
            ? (context, child) => ColoredBox(
                  color: const Color(0xFF0F1A2B),
                  child: Center(
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: child),
                  ),
                )
            : null,
        home: const IntroScreen(),
      );
}
