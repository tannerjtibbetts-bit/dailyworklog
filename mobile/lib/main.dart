import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/models.dart';
import 'data/store.dart';
import 'data/training_import.dart';
import 'screens/intro_screen.dart';
import 'ui/common.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.open();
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
        title: 'Daily Work Log',
        navigatorKey: appNavigator,
        debugShowCheckedModeBanner: false,
        theme: appTheme(),
        home: const IntroScreen(),
      );
}
