// Sign-in for every copy: accounts, the approval password, renewals and the admin, against a fake server.
import 'dart:convert';

import 'package:dailyworklog/account/account.dart';
import 'package:dailyworklog/account/account_api.dart';
import 'package:dailyworklog/account/account_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A small stand-in for the Supabase project and setup.sql.
class FakeServer {
  final users = <String, String>{}; // email -> password
  final ids = <String, String>{};
  final members = <String, Map<String, Object?>>{};
  final admins = <String>{};
  String adminEmail = 'boss@example.com';
  String? approval;
  DateTime? approvalExpires;
  bool offline = false;
  final calls = <String>[];

  String _token(String email) => 'tok-$email';

  Map<String, Object?> _session(String email) => {
    'access_token': _token(email),
    'refresh_token': 'ref-$email',
    'expires_in': 3600,
    'user': {'id': ids[email], 'email': email},
  };

  Map<String, Object?> _status(String email) {
    final m = members[email];
    return {
      'admin': admins.contains(email),
      'member': m != null,
      'removed': m?['removed'] ?? false,
      'expires_at': m?['expires_at'],
      'years': m?['years'],
      'name': m?['name'],
      'password_expires_at': admins.contains(email) ? approvalExpires?.toUtc().toIso8601String() : null,
      'admin_can_claim': !admins.contains(email) && email == adminEmail,
    };
  }

  late final client = MockClient((r) async {
    if (offline) throw const SocketExceptionLike();
    final path = r.url.path + (r.url.query.isEmpty ? '' : '?${r.url.query}');
    calls.add(path);
    final body = r.body.isEmpty ? <String, Object?>{} : jsonDecode(r.body) as Map<String, Object?>;
    final auth = r.headers['Authorization'] ?? '';
    final who = auth.startsWith('Bearer tok-') ? auth.substring('Bearer tok-'.length) : null;
    http.Response ok(Object? j) => http.Response(jsonEncode(j), 200);
    http.Response err(int s, String msg, [String code = '']) =>
        http.Response(jsonEncode({'message': msg, 'code': code, 'error_code': code}), s);
    switch (path) {
      case '/auth/v1/signup':
        final e = body['email'] as String;
        if (users.containsKey(e)) return err(422, 'User already registered', 'user_already_exists');
        users[e] = body['password'] as String;
        ids[e] = 'id-${ids.length}';
        return ok(_session(e));
      case '/auth/v1/token?grant_type=password':
        final e = body['email'] as String;
        if (users[e] != body['password']) return err(400, 'Invalid login credentials', 'invalid_credentials');
        return ok(_session(e));
      case '/auth/v1/user':
        users[who!] = body['password'] as String;
        return ok({'id': ids[who]});
      case '/auth/v1/recover':
        return ok({});
      case '/auth/v1/verify':
        if (body['token'] != '123456') return err(403, 'Token has expired or is invalid', 'otp_expired');
        return ok(_session(body['email'] as String));
      case '/auth/v1/logout':
        return http.Response('', 204);
    }
    if (who == null) return err(401, 'JWT expired');
    switch (path) {
      case '/rest/v1/rpc/dwf_status':
        return ok(_status(who));
      case '/rest/v1/rpc/dwf_claim_admin':
        if (who != adminEmail) return err(400, 'not_admin');
        admins.add(who);
        return ok(_status(who));
      case '/rest/v1/rpc/dwf_redeem':
        if (members[who]?['removed'] == true) return err(400, 'removed');
        if (approval == null) return err(400, 'no_approval_password');
        if (body['p_password'] != approval) return ok({'error': 'wrong_password'});
        members[who] = {
          'name': body['p_name'],
          'phone': body['p_phone'],
          'removed': false,
          'years': 1,
          'expires_at': DateTime.now().add(const Duration(days: 365)).toUtc().toIso8601String(),
        };
        return ok(_status(who));
      case '/rest/v1/rpc/dwf_admin_set_password':
        if (!admins.contains(who)) return err(400, 'not_admin');
        approval = body['p_password'] as String;
        approvalExpires = DateTime.now().add(const Duration(days: 365));
        return ok(_status(who));
      case '/rest/v1/rpc/dwf_admin_settings':
        return ok({'default_years': 1});
      case '/rest/v1/rpc/dwf_admin_set_default_years' ||
          '/rest/v1/rpc/dwf_admin_set_years' ||
          '/rest/v1/rpc/dwf_admin_set_removed':
        return http.Response('', 204);
      case '/rest/v1/rpc/dwf_admin_members':
        return ok([
          for (final e in members.keys)
            {
              'user_id': ids[e],
              'email': e,
              'name': members[e]!['name'],
              'phone': members[e]!['phone'] ?? '',
              'years': 1,
              'removed': false,
              'started_at': DateTime.now().toUtc().toIso8601String(),
              'expires_at':
                  members[e]!['expires_at'] ?? DateTime.now().add(const Duration(days: 300)).toUtc().toIso8601String(),
            },
        ]);
      case '/rest/v1/rpc/dwf_delete_my_account':
        users.remove(who);
        members.remove(who);
        return http.Response('', 204);
    }
    return err(404, 'no such function');
  });
}

class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
}

/// Lets the (fake) network answer, then draws the result.
Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump();
  }
}

void main() {
  late FakeServer server;

  setUp(() {
    server = FakeServer();
    Account.resetForTest();
    Account.enabled = true;
    Account.store = MemoryAccountStore();
    Account.api = AccountApi(client: server.client, url: 'https://x.supabase.co', key: 'k');
  });

  tearDown(() => Account.enabled = false);

  test('sign-in is off unless the app turns it on', () async {
    Account.enabled = false;
    expect(await Account.need(), AccountNeed.ok);
  });

  test('no account: sign in first', () async {
    expect(await Account.need(), AccountNeed.signIn);
  });

  test('admin: first sign-up becomes admin, chooses a password, sets the approval password', () async {
    expect(await Account.createAccount('boss@example.com', ''), AccountNeed.setPassword);
    expect(Account.status!.admin, isTrue);
    await Account.setPassword('bosspass99');
    expect(await Account.need(), AccountNeed.ok);
    expect(server.users['boss@example.com'], 'bosspass99');
    expect(Account.status!.adminWarning(), contains('no working approval password'));
    await Account.setApprovalPassword('crew2027');
    expect(server.approval, 'crew2027');
    expect(Account.status!.adminWarning(), isNull); // a year away
    expect(
      Account.status!.adminWarning(DateTime.now().add(const Duration(days: 340))),
      contains('The approval password runs out in'),
    );
  });

  test('crew: wrong approval password, then the right one, then their own password', () async {
    server.approval = 'crew2027';
    await expectLater(
      Account.createAccount('crew@x.com', 'nope', name: 'Crew Guy'),
      throwsA(isA<AccountError>().having((e) => e.code, 'code', 'wrong_password')),
    );
    // The account exists now; next time the app asks for the approval password again.
    expect(await Account.need(), AccountNeed.approval);
    // Tapping "Create account" again with the right one works (doesn't say the email is taken).
    expect(await Account.createAccount('crew@x.com', 'crew2027', name: 'Crew Guy'), AccountNeed.setPassword);
    await Account.redeem('crew2027', name: 'Crew Guy');
    expect(await Account.need(), AccountNeed.setPassword);
    await Account.setPassword('mypassword1');
    expect(await Account.need(), AccountNeed.ok);
    // Signed out and back in with the new password.
    await Account.signOut();
    expect(await Account.need(), AccountNeed.signIn);
    expect(await Account.signIn('crew@x.com', 'mypassword1'), AccountNeed.ok);
    await expectLater(
      Account.signIn('crew@x.com', 'wrong'),
      throwsA(isA<AccountError>().having((e) => e.code, 'code', 'bad_login')),
    );
  });

  test('no internet: opens on the saved answer, but not the very first time', () async {
    server.approval = 'crew2027';
    await Account.createAccount('crew@x.com', 'crew2027');
    await Account.setPassword('mypassword1');
    server.offline = true;
    expect(await Account.need(), AccountNeed.ok);
    await Account.signOut();
    expect(await Account.need(), AccountNeed.signIn);
    await expectLater(
      Account.signIn('crew@x.com', 'x'),
      throwsA(isA<AccountError>().having((e) => e.code, 'code', 'offline')),
    );
  });

  test('membership: renew when it ran out, removed, and warnings from 30 days', () {
    final now = DateTime(2027, 6, 1);
    MemberStatus m(DateTime e, {bool removed = false}) => MemberStatus(member: true, expiresAt: e, removed: removed);
    expect(m(DateTime(2027, 5, 31)).need(now), AccountNeed.renew);
    expect(m(DateTime(2027, 9, 1), removed: true).need(now), AccountNeed.removed);
    expect(m(DateTime(2027, 9, 1)).need(now), AccountNeed.ok);
    expect(m(DateTime(2027, 9, 1)).memberWarning(now), isNull);
    expect(m(DateTime(2027, 6, 30)).memberWarning(now), contains('in 29 days'));
    expect(m(DateTime(2027, 6, 2)).memberWarning(now), contains('tomorrow'));
    expect(const MemberStatus().need(now), AccountNeed.approval);
    expect(const MemberStatus(admin: true).need(now), AccountNeed.ok);
  });

  test('forgot password: the emailed code sets a new one', () async {
    server.approval = 'crew2027';
    await Account.createAccount('crew@x.com', 'crew2027');
    await Account.setPassword('first-pass');
    await Account.signOut();
    await Account.sendResetCode('crew@x.com');
    await expectLater(
      Account.resetPassword('crew@x.com', '000000', 'second-pass'),
      throwsA(isA<AccountError>().having((e) => e.code, 'code', 'bad_code')),
    );
    expect(await Account.resetPassword('crew@x.com', '123456', 'second-pass'), AccountNeed.ok);
    expect(server.users['crew@x.com'], 'second-pass');
  });

  test('delete my account', () async {
    server.approval = 'crew2027';
    await Account.createAccount('crew@x.com', 'crew2027');
    await Account.deleteAccount();
    expect(server.users.containsKey('crew@x.com'), isFalse);
    expect(await Account.need(), AccountNeed.signIn);
  });

  test('every error has plain words', () {
    for (final c in ['offline', 'bad_login', 'email_taken', 'wrong_password', 'too_many_tries', 'removed', 'x']) {
      expect(Account.explain(AccountError(c)), isNotEmpty);
    }
  });

  testWidgets('screens: create an account with the approval password, then choose a password', (t) async {
    server.approval = 'crew2027';
    var opened = false;
    await t.pumpWidget(
      MaterialApp(
        home: AccountScreen(need: AccountNeed.signIn, then: (_) => opened = true),
      ),
    );
    expect(find.text('Sign in'), findsWidgets);
    await t.tap(find.text('Create an account'));
    await t.pumpAndSettle();
    final boxes = find.byType(TextField);
    await t.enterText(boxes.at(0), 'Crew Guy');
    await t.enterText(boxes.at(1), '5065550100');
    await t.enterText(boxes.at(2), 'crew@x.com');
    await t.enterText(boxes.at(3), 'crew2027');
    await t.tap(find.text('Create account'));
    await settle(t);
    expect(find.text('Choose your password'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), 'mypassword1');
    await t.enterText(find.byType(TextField).at(1), 'different1');
    await t.tap(find.text('Save password'));
    await t.pumpAndSettle();
    expect(find.text("The two passwords don't match."), findsOneWidget);
    await t.enterText(find.byType(TextField).at(1), 'mypassword1');
    await t.tap(find.text('Save password'));
    await settle(t);
    expect(opened, isTrue);
    expect(server.users['crew@x.com'], 'mypassword1');
  });
}
