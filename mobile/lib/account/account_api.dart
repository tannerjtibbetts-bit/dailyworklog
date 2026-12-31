// Talks to the app's Supabase project: email + password accounts (Supabase Auth) and the
// approval-password / membership functions in supabase/setup.sql.
import 'dart:convert';

import 'package:http/http.dart' as http;

/// The app's Supabase project. The URL and the publishable (anon) key are public by design: what each
/// person may do is checked on the server (row level security and the functions in setup.sql).
class AccountConfig {
  static const url = 'https://clxngdlmtxrsqwcfynxi.supabase.co';
  static const publishableKey = 'sb_publishable_GLfpg0Q07iFAFobhlvS71g_60kaSKCX';
}

/// A signed-in session.
class Session {
  final String accessToken;
  final String refreshToken;

  /// When [accessToken] stops working.
  final DateTime expiresAt;
  final String userId;
  final String email;

  const Session(this.accessToken, this.refreshToken, this.expiresAt, this.userId, this.email);

  bool get expiringSoon => DateTime.now().isAfter(expiresAt.subtract(const Duration(minutes: 2)));

  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt.millisecondsSinceEpoch ~/ 1000,
    'user': {'id': userId, 'email': email},
  };

  /// From Supabase's token answer (or [toJson]).
  static Session? fromJson(Object? j) {
    if (j is! Map) return null;
    final access = j['access_token'], refresh = j['refresh_token'], user = j['user'];
    if (access is! String || refresh is! String || user is! Map) return null;
    final at = j['expires_at'];
    final inSecs = j['expires_in'];
    final expires = at is num
        ? DateTime.fromMillisecondsSinceEpoch(at.toInt() * 1000)
        : DateTime.now().add(Duration(seconds: inSecs is num ? inSecs.toInt() : 3600));
    return Session(access, refresh, expires, '${user['id']}', '${user['email'] ?? ''}');
  }
}

/// Something the server said no to. [code] is a short word the screens turn into plain words.
class AccountError implements Exception {
  final String code;
  final String message;

  const AccountError(this.code, [this.message = '']);

  @override
  String toString() => 'AccountError($code, $message)';
}

class AccountApi {
  final http.Client client;
  final String url;
  final String key;

  AccountApi({http.Client? client, this.url = AccountConfig.url, this.key = AccountConfig.publishableKey})
    : client = client ?? http.Client();

  Map<String, String> _headers([String? token]) => {
    'apikey': key,
    'Authorization': 'Bearer ${token ?? key}',
    'Content-Type': 'application/json',
  };

  Future<Object?> _send(String method, String path, Object? body, {String? token}) async {
    final uri = Uri.parse('$url$path');
    http.Response r;
    try {
      final req = http.Request(method, uri)..headers.addAll(_headers(token));
      if (body != null) req.body = jsonEncode(body);
      r = await http.Response.fromStream(await client.send(req).timeout(const Duration(seconds: 20)));
    } catch (e) {
      throw AccountError('offline', '$e');
    }
    Object? j;
    try {
      j = r.body.isEmpty ? null : jsonDecode(r.body);
    } catch (_) {
      j = r.body;
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return j;
    throw _error(r.statusCode, j);
  }

  static AccountError _error(int status, Object? j) {
    final m = j is Map ? j : const {};
    final text = '${m['message'] ?? m['msg'] ?? m['error_description'] ?? m['error'] ?? j ?? ''}';
    final code = '${m['error_code'] ?? m['code'] ?? ''}';
    // Our own functions raise a short word (raise exception 'wrong_password').
    const ours = [
      'not_signed_in',
      'too_many_tries',
      'removed',
      'no_approval_password',
      'wrong_password',
      'not_admin',
      'too_short',
      'bad_years',
      'not_yourself',
      'not_member',
      'not_owner',
      'not_approved',
      'taken',
      'bad_code',
    ];
    for (final w in ours) {
      if (text == w) return AccountError(w, text);
    }
    final low = '$code $text'.toLowerCase();
    if (low.contains('invalid_credentials') || low.contains('invalid login')) {
      return AccountError('bad_login', text);
    }
    if (low.contains('user_already_exists') || low.contains('already registered')) {
      return AccountError('email_taken', text);
    }
    if (low.contains('weak_password') || low.contains('password should')) return AccountError('weak_password', text);
    if (low.contains('email_address_invalid') || low.contains('invalid format')) {
      return AccountError('bad_email', text);
    }
    if (low.contains('otp_expired') || low.contains('token has expired') || low.contains('invalid otp')) {
      return AccountError('bad_code', text);
    }
    if (low.contains('rate limit') || status == 429) return AccountError('slow_down', text);
    if (low.contains('email_not_confirmed')) return AccountError('email_not_confirmed', text);
    if (status == 401 || low.contains('jwt')) return AccountError('session_ended', text);
    return AccountError('server', text);
  }

  Session _session(Object? j) {
    final s = Session.fromJson(j);
    if (s == null) throw const AccountError('email_not_confirmed', 'No session after sign-up');
    return s;
  }

  Future<Session> signUp(String email, String password) async =>
      _session(await _send('POST', '/auth/v1/signup', {'email': email.trim(), 'password': password}));

  Future<Session> signIn(String email, String password) async => _session(
    await _send('POST', '/auth/v1/token?grant_type=password', {'email': email.trim(), 'password': password}),
  );

  Future<Session> refresh(String refreshToken) async =>
      _session(await _send('POST', '/auth/v1/token?grant_type=refresh_token', {'refresh_token': refreshToken}));

  /// Emails a 6-digit code (and a link) to reset the password.
  Future<void> sendResetCode(String email) => _send('POST', '/auth/v1/recover', {'email': email.trim()});

  /// The code from the reset email signs you in, so a new password can be set.
  Future<Session> verifyResetCode(String email, String code) async => _session(
    await _send('POST', '/auth/v1/verify', {'type': 'recovery', 'email': email.trim(), 'token': code.trim()}),
  );

  Future<void> setPassword(Session s, String password) =>
      _send('PUT', '/auth/v1/user', {'password': password}, token: s.accessToken);

  Future<void> signOut(Session s) async {
    try {
      await _send('POST', '/auth/v1/logout', null, token: s.accessToken);
    } catch (_) {}
  }

  /// One of the dwf_ functions in setup.sql.
  /// Uploads a photo or document to the project's folder in file storage. Already there counts as done.
  Future<void> uploadFile(Session s, String path, List<int> bytes) async {
    http.Response r;
    try {
      final req = http.Request('POST', Uri.parse('$url/storage/v1/object/project-files/$path'))
        ..headers.addAll({'apikey': key, 'Authorization': 'Bearer ${s.accessToken}',
          'Content-Type': 'application/octet-stream'})
        ..bodyBytes = bytes;
      r = await http.Response.fromStream(await client.send(req).timeout(const Duration(seconds: 120)));
    } catch (e) {
      throw AccountError('offline', '$e');
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return;
    if (r.statusCode == 409 || r.body.contains('Duplicate') || r.body.contains('already exists')) return;
    throw AccountError(r.statusCode == 403 ? 'not_member' : 'server', r.body);
  }

  /// Downloads a photo or document; null when it isn't there (yet).
  Future<List<int>?> downloadFile(Session s, String path) async {
    http.Response r;
    try {
      final req = http.Request('GET', Uri.parse('$url/storage/v1/object/authenticated/project-files/$path'))
        ..headers.addAll({'apikey': key, 'Authorization': 'Bearer ${s.accessToken}'});
      r = await http.Response.fromStream(await client.send(req).timeout(const Duration(seconds: 120)));
    } catch (e) {
      throw AccountError('offline', '$e');
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return r.bodyBytes;
    if (r.statusCode == 400 || r.statusCode == 404) return null;
    throw AccountError('server', r.body);
  }

  Future<Object?> rpc(Session s, String name, [Map<String, Object?> params = const {}]) async {
    final j = await _send('POST', '/rest/v1/rpc/$name', params, token: s.accessToken);
    // Some answers say no without an error status ({"error": "wrong_password"}), so the try is still counted.
    if (j is Map && j['error'] is String) throw _error(400, {'message': j['error']});
    return j;
  }
}
