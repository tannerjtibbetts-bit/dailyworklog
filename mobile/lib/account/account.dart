// Sign-in for every copy of Daily Work Flow: an email + password account, approved once with the
// admin's approval password, for 1 or 2 years. The server decides (supabase/setup.sql); the last answer
// is kept so the app also opens without internet until the membership runs out.
import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_api.dart';

/// What has to happen before the app opens.
enum AccountNeed {
  /// No account on this device: sign in or create one.
  signIn,

  /// Signed in but not approved yet: enter the approval password.
  approval,

  /// The membership ran out: enter the current approval password and set a new password.
  renew,

  /// The admin removed this person's approval.
  removed,

  /// Approved just now: choose your own password.
  setPassword,

  /// No internet, and nothing saved yet that lets the app open.
  offline,

  /// Go in.
  ok,
}

/// The server's answer about this person (dwf_status), kept for when there is no internet.
class MemberStatus {
  final bool admin;
  final bool member;
  final bool removed;
  final DateTime? expiresAt;
  final int years;
  final String name;

  /// Admins only: when the current approval password stops working.
  final DateTime? passwordExpiresAt;

  /// This account's email is the admin email in setup.sql, so it can become the admin.
  final bool adminCanClaim;

  const MemberStatus({
    this.admin = false,
    this.member = false,
    this.removed = false,
    this.expiresAt,
    this.years = 1,
    this.name = '',
    this.passwordExpiresAt,
    this.adminCanClaim = false,
  });

  static DateTime? _date(Object? v) => v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toLocal() : null;

  static MemberStatus fromJson(Object? j) {
    final m = j is Map ? j : const {};
    return MemberStatus(
      admin: m['admin'] == true,
      member: m['member'] == true,
      removed: m['removed'] == true,
      expiresAt: _date(m['expires_at']),
      years: m['years'] is num ? (m['years'] as num).toInt() : 1,
      name: '${m['name'] ?? ''}',
      passwordExpiresAt: _date(m['password_expires_at']),
      adminCanClaim: m['admin_can_claim'] == true,
    );
  }

  Map<String, Object?> toJson() => {
    'admin': admin,
    'member': member,
    'removed': removed,
    'expires_at': expiresAt?.toUtc().toIso8601String(),
    'years': years,
    'name': name,
    'password_expires_at': passwordExpiresAt?.toUtc().toIso8601String(),
    'admin_can_claim': adminCanClaim,
  };

  AccountNeed need([DateTime? now]) {
    final t = now ?? DateTime.now();
    if (admin) return AccountNeed.ok;
    if (removed) return AccountNeed.removed;
    if (!member) return AccountNeed.approval;
    if (expiresAt == null || !expiresAt!.isAfter(t)) return AccountNeed.renew;
    return AccountNeed.ok;
  }

  /// Whole days until [d] (0 = today or past).
  static int daysUntil(DateTime d, [DateTime? now]) {
    final t = now ?? DateTime.now();
    final a = DateTime(t.year, t.month, t.day), b = DateTime(d.year, d.month, d.day);
    return max(0, b.difference(a).inDays);
  }

  /// A warning when the membership runs out within 30 days (from 30 and from 7 days), else null.
  String? memberWarning([DateTime? now]) {
    if (admin || expiresAt == null || need(now) != AccountNeed.ok) return null;
    final d = daysUntil(expiresAt!, now);
    if (d > 30) return null;
    final when = d == 0 ? 'today' : (d == 1 ? 'tomorrow' : 'in $d days');
    return 'Your approval runs out $when (${_day(expiresAt!)}). Ask the admin for the current approval password '
        'to renew it.';
  }

  /// For the admin: a reminder from 30 days before the approval password runs out (also 7 days, and on the day).
  String? adminWarning([DateTime? now]) {
    if (!admin) return null;
    final p = passwordExpiresAt;
    if (p == null || !p.isAfter(now ?? DateTime.now())) {
      return 'There is no working approval password, so nobody new can join. Set one in Admin.';
    }
    final d = daysUntil(p, now);
    if (d > 30) return null;
    final when = d == 0 ? 'today' : (d == 1 ? 'tomorrow' : 'in $d days');
    return 'The approval password runs out $when (${_day(p)}). Set a new one in Admin.';
  }

  static String _day(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${m[d.month - 1]} ${d.day}, ${d.year}';
  }
}

/// One person in the admin's member list.
class Member {
  final String userId, email, name, phone;
  final int years;
  final DateTime? startedAt, expiresAt;
  final bool removed, admin;

  const Member(
    this.userId,
    this.email,
    this.name,
    this.phone,
    this.years,
    this.startedAt,
    this.expiresAt,
    this.removed,
    this.admin,
  );

  static Member fromJson(Map j) => Member(
    '${j['user_id']}',
    '${j['email'] ?? ''}',
    '${j['name'] ?? ''}',
    '${j['phone'] ?? ''}',
    j['years'] is num ? (j['years'] as num).toInt() : 1,
    MemberStatus._date(j['started_at']),
    MemberStatus._date(j['expires_at']),
    j['removed'] == true,
    j['admin'] == true,
  );
}

/// Where the session and the last status are kept (secure storage, or plain settings if a computer has none).
abstract class AccountStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class DeviceAccountStore implements AccountStore {
  static const _secure = FlutterSecureStorage();

  @override
  Future<String?> read(String key) async {
    try {
      final v = await _secure.read(key: key);
      if (v != null) return v;
    } catch (_) {}
    return (await SharedPreferences.getInstance()).getString(key);
  }

  @override
  Future<void> write(String key, String? value) async {
    final p = await SharedPreferences.getInstance();
    try {
      if (value == null) {
        await _secure.delete(key: key);
      } else {
        await _secure.write(key: key, value: value);
      }
      await p.remove(key);
      return;
    } catch (_) {}
    if (value == null) {
      await p.remove(key);
    } else {
      await p.setString(key, value);
    }
  }
}

class MemoryAccountStore implements AccountStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String? value) async => value == null ? data.remove(key) : data[key] = value;
}

class Account {
  /// Sign-in is on in the app (main.dart); tests that don't test it leave it off.
  static bool enabled = false;
  static AccountApi api = AccountApi();
  static AccountStore store = DeviceAccountStore();

  static const _kSession = 'dwf.account.session';
  static const _kStatus = 'dwf.account.status';
  static const _kSetPassword = 'dwf.account.setPassword';

  static Session? _session;
  static MemberStatus? _status;

  /// The last status (from the server, or saved).
  static MemberStatus? get status => _status;

  static String get email => _session?.email ?? '';

  static Future<void> _save(Session? s) async {
    _session = s;
    await store.write(_kSession, s == null ? null : jsonEncode(s.toJson()));
  }

  static Future<void> _saveStatus(MemberStatus? m) async {
    _status = m;
    await store.write(_kStatus, m == null ? null : jsonEncode(m.toJson()));
  }

  static Future<Session?> _load() async {
    if (_session != null) return _session;
    final s = await store.read(_kSession);
    if (s == null) return null;
    try {
      _session = Session.fromJson(jsonDecode(s));
    } catch (_) {}
    final st = await store.read(_kStatus);
    if (st != null) {
      try {
        _status = MemberStatus.fromJson(jsonDecode(st));
      } catch (_) {}
    }
    return _session;
  }

  /// A session that works now (refreshed if needed). Throws offline if it can't be refreshed.
  static Future<Session> _live() async {
    final s = await _load();
    if (s == null) throw const AccountError('not_signed_in');
    if (!s.expiringSoon) return s;
    try {
      final n = await api.refresh(s.refreshToken);
      await _save(n);
      return n;
    } on AccountError catch (e) {
      if (e.code != 'offline' && e.code != 'slow_down' && e.code != 'server') {
        await _forget(); // the server ended the session (signed out elsewhere, account deleted)
      }
      rethrow;
    }
  }

  /// A working session for other parts of the app (sharing). Throws when signed out or offline.
  static Future<Session> session() => _live();

  /// True when signed in on this device (the app may still be offline).
  static Future<bool> signedIn() async => await _load() != null;

  /// Called when this device signs out or the account is gone (sharing forgets its state).
  static Future<void> Function()? onForget;

  static Future<void> _forget() async {
    await onForget?.call();
    await _save(null);
    await _saveStatus(null);
    await store.write(_kSetPassword, null);
  }

  /// Asks the server what this person may do, and keeps the answer.
  static Future<MemberStatus> refreshStatus() async {
    final s = await _live();
    final st = MemberStatus.fromJson(await api.rpc(s, 'dwf_status'));
    await _saveStatus(st);
    return st;
  }

  /// What has to happen before the app opens.
  static Future<AccountNeed> need() async {
    if (!enabled) return AccountNeed.ok;
    final s = await _load();
    if (s == null) return AccountNeed.signIn;
    MemberStatus st;
    try {
      st = await refreshStatus();
      if (st.adminCanClaim) {
        // The admin email from setup.sql (also when it was added after the account was made).
        st = MemberStatus.fromJson(await api.rpc(await _live(), 'dwf_claim_admin'));
        await _saveStatus(st);
      }
    } on AccountError catch (e) {
      if (e.code == 'not_signed_in' || e.code == 'session_ended') return AccountNeed.signIn;
      final saved = _status;
      if (saved == null) return AccountNeed.offline;
      st = saved; // no internet: the last answer counts until the membership runs out
    }
    final n = st.need();
    if (n == AccountNeed.ok && await store.read(_kSetPassword) == 'yes') return AccountNeed.setPassword;
    return n;
  }

  static String _tempPassword() {
    final r = Random.secure();
    const chars = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return List.generate(32, (_) => chars[r.nextInt(chars.length)]).join();
  }

  /// A new account: approved with the admin's approval password (or, for the admin's own email, made admin),
  /// then the person chooses their own password ([setPassword]).
  static Future<AccountNeed> createAccount(
    String email,
    String approvalPassword, {
    String name = '',
    String phone = '',
  }) async {
    // A second try after a wrong approval password: the account was already made on this device, so keep it.
    final had = await _load();
    if (had == null || had.email.toLowerCase() != email.trim().toLowerCase()) {
      final s = await api.signUp(email, _tempPassword());
      await _save(s);
      await store.write(_kSetPassword, 'yes');
    }
    var st = await refreshStatus();
    if (st.adminCanClaim) {
      st = MemberStatus.fromJson(await api.rpc(await _live(), 'dwf_claim_admin'));
      await _saveStatus(st);
    } else {
      await redeem(approvalPassword, name: name, phone: phone);
    }
    return need();
  }

  /// The approval password: joins, or renews a membership that ran out.
  static Future<MemberStatus> redeem(String approvalPassword, {String name = '', String phone = ''}) async {
    final s = await _live();
    final st = MemberStatus.fromJson(
      await api.rpc(s, 'dwf_redeem', {
        'p_password': approvalPassword,
        'p_name': name.trim().isEmpty ? null : name.trim(),
        'p_phone': phone.trim().isEmpty ? null : phone.trim(),
      }),
    );
    await _saveStatus(st);
    return st;
  }

  /// Renewing: the current approval password, then a new account password.
  static Future<void> renew(String approvalPassword, String newPassword) async {
    await redeem(approvalPassword);
    await setPassword(newPassword);
  }

  static Future<AccountNeed> signIn(String email, String password) async {
    await _save(await api.signIn(email, password));
    await store.write(_kSetPassword, null);
    return need();
  }

  static Future<void> setPassword(String password) async {
    await api.setPassword(await _live(), password);
    await store.write(_kSetPassword, null);
  }

  static Future<void> sendResetCode(String email) => api.sendResetCode(email);

  /// Forgot password: the code from the email, then a new password.
  static Future<AccountNeed> resetPassword(String email, String code, String newPassword) async {
    final s = await api.verifyResetCode(email, code);
    await _save(s);
    await api.setPassword(s, newPassword);
    await store.write(_kSetPassword, null);
    return need();
  }

  static Future<void> signOut() async {
    final s = await _load();
    if (s != null) await api.signOut(s);
    await _forget();
  }

  /// Deletes the account on the server (Apple requires this in the app). Work on the device stays.
  static Future<void> deleteAccount() async {
    await api.rpc(await _live(), 'dwf_delete_my_account');
    await _forget();
  }

  // ----- admin -----

  static Future<void> setApprovalPassword(String password) async {
    await _saveStatus(
      MemberStatus.fromJson(await api.rpc(await _live(), 'dwf_admin_set_password', {'p_password': password})),
    );
  }

  static Future<List<Member>> members() async {
    final j = await api.rpc(await _live(), 'dwf_admin_members');
    return [
      if (j is List)
        for (final m in j)
          if (m is Map) Member.fromJson(m),
    ];
  }

  static Future<int> defaultYears() async {
    final j = await api.rpc(await _live(), 'dwf_admin_settings');
    return j is Map && j['default_years'] == 2 ? 2 : 1;
  }

  static Future<void> setDefaultYears(int years) async =>
      api.rpc(await _live(), 'dwf_admin_set_default_years', {'p_years': years});

  static Future<void> setYears(String userId, int years) async =>
      api.rpc(await _live(), 'dwf_admin_set_years', {'p_user': userId, 'p_years': years});

  static Future<void> setRemoved(String userId, bool removed) async =>
      api.rpc(await _live(), 'dwf_admin_set_removed', {'p_user': userId, 'p_removed': removed});

  /// Plain words for an error, for the screens.
  static String explain(Object e) {
    final code = e is AccountError ? e.code : 'server';
    return switch (code) {
      'offline' => 'No internet connection. Connect to Wi-Fi or mobile data and try again.',
      'bad_login' => "That email and password don't match. Check them, or tap \"Forgot password?\".",
      'email_taken' => 'There is already an account with that email. Tap "Sign in" instead.',
      'weak_password' => 'Choose a longer password: at least 8 letters or numbers.',
      'bad_email' => "That email address doesn't look right.",
      'bad_code' => "That code didn't work or has run out. Ask for a new one.",
      'slow_down' => 'Too many tries for now. Wait a few minutes and try again.',
      'too_many_tries' => 'Too many wrong approval passwords. Wait 15 minutes and try again.',
      'wrong_password' => "That isn't the current approval password. Check it with the admin.",
      'no_approval_password' => "The admin hasn't set an approval password yet (or it ran out). Ask the admin.",
      'removed' => 'The admin removed your approval. Ask the admin if you need it back.',
      'not_admin' => 'Only the admin can do that.',
      'too_short' => 'The approval password needs at least 6 letters or numbers.',
      'not_yourself' => "You can't remove your own approval.",
      'not_member' => "You're not in that project any more.",
      'not_owner' => 'Only the person who shared the project can do that.',
      'not_approved' => 'Your approval has run out. Close and open the app to renew it.',
      'taken' => 'This project is already shared by someone else.',
      'session_ended' || 'not_signed_in' => 'You were signed out. Please sign in again.',
      'email_not_confirmed' => 'This account still needs its email confirmed. Ask the admin to check the setup.',
      _ => 'Something went wrong on the server. Please try again in a minute.',
    };
  }

  /// For tests: forget everything kept in memory.
  static void resetForTest() {
    _session = null;
    _status = null;
  }
}
