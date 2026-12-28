// Pictures of the account screens for the user manual (assets/manual/account_*.png). Not part of the normal
// tests. Run from mobile/:  flutter test test_demo/manual_account_shots_test.dart --update-goldens
// then shrink to 720 x 1560 into assets/manual/.
import 'package:dailyworklog/account/account.dart';
import 'package:dailyworklog/account/account_api.dart';
import 'package:dailyworklog/account/account_screens.dart';
import 'package:dailyworklog/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/account_test.dart' show FakeServer, settle;
import 'demo_video_test.dart' show loadFonts;

void main() {
  testWidgets('account shots', (t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    await loadFonts();
    final server = FakeServer()..approval = 'crew2027';
    Account.resetForTest();
    Account.enabled = true;
    Account.store = MemoryAccountStore();
    Account.api = AccountApi(client: server.client, url: 'https://x.supabase.co', key: 'k');

    Future<void> app(Widget home) async {
      await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme(), home: home));
      await t.pumpAndSettle();
    }

    Future<void> shot(String name) =>
        expectLater(find.byType(MaterialApp).first, matchesGoldenFile('shots/$name.png'));

    await app(AccountScreen(need: AccountNeed.signIn, then: (_) {}));
    await t.enterText(find.byType(TextField).at(0), 'sam.crew@example.com');
    await t.enterText(find.byType(TextField).at(1), 'password1');
    await t.pump();
    await shot('account_signin');

    await t.tap(find.text('Create an account'));
    await t.pumpAndSettle();
    final boxes = find.byType(TextField);
    await t.enterText(boxes.at(0), 'Sam Crew');
    await t.enterText(boxes.at(1), '506 555 0100');
    await t.enterText(boxes.at(2), 'sam.crew@example.com');
    await t.enterText(boxes.at(3), 'crew2027');
    await t.pump();
    await shot('account_create');

    await t.tap(find.text('Create account'));
    await settle(t);
    await shot('account_password');

    await t.pumpWidget(const SizedBox());
    await app(AccountScreen(need: AccountNeed.renew, then: (_) {}));
    await shot('account_renew');

    // Admin, with two members.
    await t.pumpWidget(const SizedBox());
    Account.resetForTest();
    Account.store = MemoryAccountStore();
    await t.runAsync(() async {
      await Account.createAccount('boss@example.com', '');
      await Account.setPassword('bosspass99');
      await Account.setApprovalPassword('crew2027');
    });
    server.members['jo.lift@example.com'] = {'name': 'Jo Lift', 'removed': false};
    server.ids['jo.lift@example.com'] = 'id-9';
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme(), home: const AdminScreen()));
    await settle(t);
    await shot('account_admin');
  });
}
