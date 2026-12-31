// Pictures of live sharing for the user manual (assets/manual/share_*.png). Not part of the normal tests.
// Run from mobile/:  flutter test test_demo/manual_share_shots_test.dart --update-goldens
// then shrink to 720 x 1560 into assets/manual/.
import 'dart:io';

import 'package:dailyworklog/account/account.dart';
import 'package:dailyworklog/account/account_api.dart';
import 'package:dailyworklog/data/models.dart';
import 'package:dailyworklog/data/store.dart';
import 'package:dailyworklog/share/live_sync.dart';
import 'package:dailyworklog/share/share_screens.dart';
import 'package:dailyworklog/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/account_test.dart' show FakeServer, settle;
import '../test/live_sync_test.dart' show FakeShare;
import 'demo_video_test.dart' show loadFonts;

void main() {
  testWidgets('share shots', (t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    await loadFonts();
    final acc = FakeServer()..approval = 'crew2027';
    final server = FakeShare(acc);
    Account.resetForTest();
    Account.enabled = true;
    Account.store = MemoryAccountStore();
    Account.api = AccountApi(client: server.client, url: 'https://x.supabase.co', key: 'k');
    LiveSync.resetForTest();
    late Store s;
    late Project p;
    await t.runAsync(() async {
      s = await Store.open(Directory.systemTemp.createTempSync('shareshots'));
      LiveSync.store = () => s;
      s.userName = 'Tanner';
      s.contactPhone = '506 555 0199';
      p = Project()
        ..name = 'Plant A Turnaround'
        ..location = 'Gate 3';
      s.projects.add(p);
      await Account.createAccount('boss@example.com', '');
      await Account.setPassword('bosspass99');
    });

    Future<void> shot(String name) =>
        expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/$name.png'));
    Future<void> app(Widget home) async {
      await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme(), home: home));
      await settle(t);
    }

    await app(SharingScreen(projectId: p.id));
    await shot('share_start');

    await t.runAsync(() async {
      await LiveSync.share(p);
      server.members[p.id]!['crew@x.com'] = {'name': 'Sam Crew', 'phone': '506 555 0100'};
      server.members[p.id]!['jo@x.com'] = {'name': 'Jo Lift', 'phone': '506 555 0142'};
      server.shared[p.id]!['code'] = 'K7PM4QXA';
      await LiveSync.sync();
    });
    await t.pumpWidget(const SizedBox());
    await app(SharingScreen(projectId: p.id));
    await shot('share_owner');

    await t.pumpWidget(const SizedBox());
    await app(Builder(
      builder: (c) => Scaffold(
        body: Center(child: TextButton(onPressed: () => joinProjectDialog(c), child: const Text('open'))),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'K7PM-4QXA');
    await t.pump();
    await shot('share_join');
    LiveSync.resetForTest();
    Account.enabled = false;
  });
}
