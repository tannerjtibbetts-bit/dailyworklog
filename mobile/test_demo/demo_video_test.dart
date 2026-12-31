// Drives the real app screens through a normal day and saves a picture after every step, plus where each tap
// was, for the demo video (presentation/make_video.py turns them into an MP4 with a moving mouse pointer).
// Not part of the normal tests. Run from mobile/:
//   flutter test test_demo/demo_video_test.dart --update-goldens
import 'dart:convert';
import 'dart:io';

import 'package:dailyworklog/data/fmt.dart';
import 'package:dailyworklog/data/models.dart';
import 'package:dailyworklog/data/store.dart';
import 'package:dailyworklog/screens/intro_screen.dart';
import 'package:dailyworklog/screens/projects_screen.dart';
import 'package:dailyworklog/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const dpr = 2.75;

bool exists(Finder f) {
  try {
    return f.evaluate().isNotEmpty;
  } catch (e) {
    // ignore: avoid_print
    print('exists: $e');
    return false;
  }
}
final steps = <Map<String, dynamic>>[];
var frame = 0;

Future<void> loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  final roboto = FontLoader('Roboto');
  for (final f in dir.listSync().whereType<File>()) {
    final n = f.path.split('/').last;
    if (n.startsWith('Roboto-') && n.endsWith('.ttf')) {
      roboto.addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
    }
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons');
  icons.addFont(Future.value(ByteData.view(File('${dir.path}/MaterialIcons-Regular.otf').readAsBytesSync().buffer)));
  await icons.load();
}

Project sampleProject() {
  final today = Fmt.todayIso();
  final p = Project()
    ..name = 'Warehouse Expansion'
    ..location = 'Building 2'
    ..crew = ['Sam Maint', 'Joe Fitter', 'Ann Rigger', 'Dan Brennan'];
  p.phones = {'Sam Maint': '226-555-0101', 'Joe Fitter': '226-555-0102', 'Ann Rigger': '226-555-0103'};
  final l = DailyLog()
    ..date = today
    ..crew = ['Sam Maint', 'Joe Fitter', 'Ann Rigger'];
  l.tasks.addAll([
    Task()
      ..title = 'Move pallets to B07'
      ..side = Task.south
      ..assignees = ['Sam Maint'],
    Task()
      ..title = 'Pack up sea can 317503 and send out of zone 2'
      ..side = Task.south,
    Task()
      ..title = 'Torque checks on pump 3'
      ..side = Task.north
      ..assignees = ['Joe Fitter'],
    Task()
      ..title = 'Set up scaffold at gate 3'
      ..side = Task.north,
    Task()..title = 'Toolbox talk at 7:00',
  ]);
  p.logs.add(l);
  p.startSheets(l);
  l.training!.rows = [
    TrainRow()
      ..name = 'Sam Maint'
      ..courseId = '69654'
      ..course = 'WORKING AT HEIGHTS - REQUALIFICATION'
      ..due = '2026-12-10',
    TrainRow()
      ..name = 'Joe Fitter'
      ..courseId = '65407'
      ..course = 'FME WORKER/MONITOR REQUAL - CBT'
      ..due = '2027-02-06',
  ];
  p.notes.add(Note()
    ..text = 'Forklift battery low - swap before lunch'
    ..tags = ['Safety concern']
    ..by = 'Tanner');
  p.notices.add(Notice()
    ..to = ['Sam Maint', 'Joe Fitter']
    ..note = 'Meet at gate 2 at 7:00'
    ..sentAt = nowMs() - 3600000);
  p.seaCans = [
    SeaCanMove()
      ..can = 'BPPU 201006-1'
      ..fromLetter = 'D'
      ..fromRow = '33'
      ..fromLevel = '1'
      ..toLetter = 'B'
      ..toRow = '7'
      ..toLevel = '2'
      ..weight = '6,370',
  ];
  return p;
}

void main() {
  late Directory dir;
  setUpAll(() async {
    await loadFonts();
    dir = await Directory.systemTemp.createTemp('dwl_demo_');
    final s = await Store.open(dir);
    s.userName = 'Tanner';
    s.workPosition = 'Foreman';
    s.links.addAll([
      Link()
        ..title = 'Observation & Coaching form'
        ..url = 'https://example.com/form',
      Link()
        ..title = 'Tool crib portal'
        ..url = 'https://example.com/tools',
    ]);
    s.contacts.add(Contact()
      ..name = 'Dana Lee'
      ..company = 'Crane dispatch'
      ..phone = '519-555-0188');
    s.projects.add(sampleProject());
  });

  testWidgets('demo', (t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = dpr;
    addTearDown(t.view.reset);

    Future<void> settle([int ms = 1200]) async {
      for (var i = 0; i < ms ~/ 100; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<String> snap() async {
      final name = 'f${(frame++).toString().padLeft(3, '0')}.png';
      await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('frames/$name'));
      return name;
    }

    var last = '';

    /// One step: the caption, then (if [target] is given) the pointer moves there and clicks.
    Future<void> step(String caption,
        {Finder? target, Future<void> Function()? action, int wait = 1200, bool tap = true}) async {
      Offset? at;
      if (target != null) {
        // Not built yet (off a long list): scroll down, then up, until it's built, then into view.
        final vertical = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
        for (var i = 0; i < 8 && !exists(target); i++) {
          await t.drag(vertical.first, const Offset(0, -300), warnIfMissed: false);
          await settle(300);
        }
        for (var i = 0; i < 16 && !exists(target); i++) {
          await t.drag(vertical.first, const Offset(0, 300), warnIfMissed: false);
          await settle(300);
        }
        // Scroll it into view only if it's off screen (scrolling a table sideways would hide the names).
        target = find.byWidget(target.evaluate().first.widget);
        final r = t.getRect(target);
        if (r.top < 70 || r.bottom > 851 - 90 || r.left < 0 || r.right > 393) await t.ensureVisible(target);
        await settle(400);
        last = await snap();
        at = t.getCenter(target) * dpr;
        if (tap) await t.tap(target, warnIfMissed: false);
      }
      if (action != null) await action();
      await settle(wait);
      final after = await snap();
      steps.add({
        'caption': caption,
        'before': target == null ? (last.isEmpty ? after : last) : last,
        'after': after,
        if (at != null) 'x': at.dx,
        if (at != null) 'y': at.dy,
      });
      last = after;
    }

    final back = find.byIcon(Icons.arrow_back);
    Finder check(int i) => find.byWidgetPredicate((w) => w.runtimeType.toString() == 'CheckCircle').first;
    Finder menuItem(String s) => find.text(s).last;

    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme(), home: const IntroScreen()));
    await step('This is Daily Work Log. It replaces the paper checklist: fields, crew, photos and reports, all on your phone.',
        wait: 2500);
    await step('Tap "Enter" to go in. (The first time, a new phone asks the app owner for access, then you pick a PIN.)',
        target: find.text('Enter'), tap: false);
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme(), home: const ProjectsScreen()));
    await step('Your projects: one for each job or area. The big + adds a project.', wait: 1500);
    await step('Tap a project to open it.', target: find.text('Warehouse Expansion'));
    await step('Inside a project: daily logs (checklists) and tabs for Notify, Links, Contacts, Notes and Sea Can Movements.',
        wait: 600);
    await step('Open today\'s daily log.', target: find.textContaining('Daily work log'));
    await step('The checklist: fields grouped by area (South, North, Unzoned), today\'s crew, and the day sheets.',
        wait: 600);
    await step('Tap the round check to complete a field. Your name and the time are stamped on it.', target: check(0));
    await step('Done fields turn green.', wait: 600);
    await step('Tap a field to open it: notes, photos, area, assigned people.',
        target: find.text('Torque checks on pump 3'));
    await step('Tick "Task is delayed" and type why.', target: find.text('Task is delayed'));
    await step('Type the reason and tap Save.', action: () async {
      await t.enterText(find.byType(TextField).last, 'Waiting on crane');
      await settle(300);
    }, wait: 400);
    await step('The delay is stamped with your name and the time.', target: menuItem('Save'));
    await step('Go back to the checklist. The delayed field shows in red.', target: back);
    await step('Tap "New Field" to add a task.', target: find.text('New Field'));
    await step('Type the task and pick its area.', action: () async {
      await t.enterText(find.byType(TextField).last, 'Clean up lay-down area');
      await settle(300);
    }, wait: 300);
    await step('Tick "South".', target: find.text('South').last, wait: 400);
    await step('Tap "Add". The new field joins the South group.', target: menuItem('Add'));
    await step('Each day has its own Overtime, Attendance and Training sheets. Open Overtime.', target: find.text('Overtime').first);
    await step('Pick a person in each row.', target: find.text('Select…').first);
    await step('Pick "Sam Maint" from your crew.', target: menuItem('Sam Maint'));
    await step('Then their answer for each day.', target: find.text('–').first);
    await step('Yes is green, No is red. Once confirmed, the whole row lights up.', target: menuItem('Yes'));
    await step('Back to the checklist.', target: back);
    await step('Open Attendance: who\'s here today.', target: find.text('Attendance').first);
    await step('Mark each person.', target: find.text('–').first);
    await step('Yes, No, Called in, Vacation, Training and more.', target: menuItem('Yes'));
    await step('Back to the checklist.', target: back);
    await step('Open Training: who needs which course, and when it\'s due.', target: find.text('Training').first);
    await step('Set the status.', target: find.text('Status').first);
    await step('Completed lights the entry green and stamps the date and time.', target: menuItem('Completed'));
    await step('Back to the checklist.', target: back);
    await step('The ⋯ menu has the report: export to PDF, Word or Excel, or email it to your report list.',
        target: find.byIcon(Icons.more_vert).first);
    await step('Close the menu.', action: () async {
      Navigator.of(t.element(find.text('Export to PDF'))).pop();
    }, wait: 600);
    await step('Back to the project.', target: back);
    await step('Notify: send a note to your crew by text.', target: find.text('Notify'));
    await step('Links: web links and forms you use, with calendar reminders.', target: find.text('Links'));
    await step('Contacts: people who aren\'t on your crew.', target: find.text('Contacts'));
    await step('Notes: your own notes, marked Safety concern, Training or Crew concern.', target: find.text('Notes'));
    await step('Sea Can Movements: where each sea can came from and where it is now.',
        target: find.text('Sea Can Movements'));
    await step('Back to your projects.', target: back);
    await step('Tap the person icon for your profile, backups, the user manual and more.',
        target: find.byIcon(Icons.person_outline).first);
    await step('Everything saves on the phone as you go. That\'s Daily Work Log.', wait: 1500);

    File('${Directory.current.path}/test_demo/frames/steps.json')
        .writeAsStringSync(const JsonEncoder.withIndent(' ').convert(steps));
  });
}
