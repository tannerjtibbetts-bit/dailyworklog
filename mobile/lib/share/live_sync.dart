// Live sharing: keeps shared projects the same on everyone's phones and computers.
// Every few seconds (and soon after each change) the app sends its changed pieces and fetches the pieces
// others changed. Two changes to the same piece are merged (merge.dart). Photos and documents go to the
// project's folder in file storage. Works offline: changes wait and go out when the internet is back.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../account/account.dart';
import '../account/account_api.dart';
import '../data/models.dart';
import '../data/store.dart';
import 'merge.dart';
import 'project_parts.dart';

/// A shared project as this device knows it.
class SharedInfo {
  final String id, name, code;
  final bool owner;
  const SharedInfo(this.id, this.name, this.code, this.owner);
}

/// Someone in a project's directory.
class ProjectMember {
  final String userId, name, phone, email;
  final bool owner, me;
  const ProjectMember(this.userId, this.name, this.phone, this.email, this.owner, this.me);
}

class LiveSync {
  /// Tests set these.
  static Store Function() store = () => Store.instance;
  static Duration every = const Duration(seconds: 10);

  /// Bumps when shared projects or their data change (screens listen to refresh).
  static final ValueNotifier<int> changes = ValueNotifier(0);

  /// '' when all is sent, else a short note ("No internet: changes wait").
  static final ValueNotifier<String> problem = ValueNotifier('');

  static Map<String, dynamic>? _state;
  static bool _running = false, _again = false, _applying = false;
  static Timer? _timer, _soon;

  static AccountApi get _api => Account.api;

  static File get _file => File('${store().dir.path}/sharing.json');

  // ---------------------------------------------------------------- state

  static Future<Map<String, dynamic>> _load() async {
    if (_state != null) return _state!;
    try {
      if (await _file.exists()) _state = Map<String, dynamic>.from(jsonDecode(await _file.readAsString()) as Map);
    } catch (_) {}
    return _state ??= {'seq': 0, 'projects': <String, dynamic>{}};
  }

  static Future<void> _save() async {
    if (_state == null) return;
    try {
      final tmp = File('${_file.path}.tmp');
      await tmp.writeAsString(jsonEncode(_state));
      await tmp.rename(_file.path);
    } catch (_) {}
  }

  static Map<String, dynamic> get _projects =>
      (_state?['projects'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};

  static Map<String, dynamic> _proj(String id) {
    final all = (_state!['projects'] as Map).cast<String, dynamic>();
    _state!['projects'] = all;
    return (all[id] = Map<String, dynamic>.from((all[id] as Map?) ?? {'parts': {}, 'files': []}));
  }

  static Map<String, dynamic> _parts(Map<String, dynamic> pr) =>
      pr['parts'] = Map<String, dynamic>.from((pr['parts'] as Map?) ?? {});

  /// Loads what this device knows (call once when the app opens).
  static Future<void> load() async {
    await _load();
    changes.value++;
  }

  static bool isShared(String projectId) => _projects.containsKey(projectId);

  static SharedInfo? info(String projectId) {
    final p = _projects[projectId];
    if (p is! Map) return null;
    return SharedInfo(projectId, '${p['name'] ?? ''}', '${p['code'] ?? ''}', p['owner'] == true);
  }

  // ---------------------------------------------------------------- running

  /// Starts the regular checks; sends changes soon after each save.
  static void start() {
    stop();
    Store.onSaved = () {
      if (_applying) return;
      _soon?.cancel();
      _soon = Timer(const Duration(seconds: 2), () => sync());
    };
    _timer = Timer.periodic(every, (_) => sync());
    unawaited(load().then((_) => sync()));
  }

  static void stop() {
    _timer?.cancel();
    _soon?.cancel();
    _timer = _soon = null;
  }

  /// Forgets everything about sharing on this device (signed out). The projects themselves stay.
  static Future<void> forget() async {
    _state = {'seq': 0, 'projects': <String, dynamic>{}};
    await _save();
    changes.value++;
  }

  /// One round: fetch others' changes, send mine, move photos. Safe to call any time.
  static Future<void> sync() async {
    if (!Account.enabled) return;
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      do {
        _again = false;
        await _once();
      } while (_again);
      problem.value = '';
    } on AccountError catch (e) {
      problem.value = e.code == 'offline' ? 'No internet: changes are kept and sent later.' : Account.explain(e);
    } catch (e) {
      problem.value = 'Live sharing: $e';
    } finally {
      _running = false;
    }
  }

  static Project? _local(String id) {
    for (final p in store().projects) {
      if (p.id == id) return p;
    }
    return null;
  }

  static Future<void> _once() async {
    final st = await _load();
    if (_projects.isEmpty && st['checked'] == true && !(await Account.signedIn())) return;
    final s = await Account.session();
    final me = '${store().userName}|${store().contactPhone}';
    if (_projects.isNotEmpty && st['me'] != me) {
      await _api.rpc(s, 'dwf_update_me', {'p_name': store().userName, 'p_phone': store().contactPhone});
      st['me'] = me;
    }

    // 1. Fetch what others changed.
    final fresh = [
      for (final e in _projects.entries)
        if (((e.value as Map)['parts'] as Map?)?.isEmpty ?? true) e.key,
    ];
    final seq = (st['seq'] as num?)?.toInt() ?? 0;
    final r = await _api.rpc(s, 'dwf_pull', {'p_since': max(0, seq - 50), 'p_new': fresh});
    final res = r is Map ? r : const {};
    st['checked'] = true;
    var changed = false;
    final serverIds = <String>{};
    for (final sp in (res['projects'] as List?) ?? const []) {
      if (sp is! Map) continue;
      final id = '${sp['id']}';
      serverIds.add(id);
      if (!_projects.containsKey(id)) _again = true; // joined on another device: fetch all of it next
      final pr = _proj(id);
      pr['owner'] = sp['owner'] == true;
      pr['code'] = '${sp['code'] ?? ''}';
      pr['name'] = '${sp['name'] ?? ''}';
    }
    for (final id in _projects.keys.toList()) {
      if (!serverIds.contains(id)) {
        (st['projects'] as Map).remove(id); // removed, left, or no longer shared: the copy here stays
        changed = true;
      }
    }

    final localParts = <String, Map<String, Object?>>{};
    Map<String, Object?> partsOf(String id) {
      final p = _local(id);
      return localParts[id] ??= p == null ? <String, Object?>{} : splitProject(p);
    }

    final touched = <String>{};
    for (final row in (res['parts'] as List?) ?? const []) {
      if (row is! Map || !_projects.containsKey('${row['project']}')) continue;
      final pid = '${row['project']}', part = '${row['part']}';
      final v = (row['version'] as num).toInt();
      final ps = _parts(_proj(pid));
      final cur = ps[part] as Map?;
      if (cur != null && ((cur['v'] as num?)?.toInt() ?? 0) >= v) continue;
      final lp = partsOf(pid);
      final remote = row['deleted'] == true ? absent : row['data'];
      final local = lp.containsKey(part) ? lp[part] : absent;
      final base = cur == null ? absent : (cur['d'] ?? absent);
      final result = cur == null && identical(local, absent) ? remote : merge(base, local, remote);
      if (identical(result, absent)) {
        lp.remove(part);
      } else {
        lp[part] = result;
      }
      ps[part] = {'v': v, 'd': row['deleted'] == true ? null : row['data']};
      touched.add(pid);
    }
    st['seq'] = max(seq, (res['seq'] as num?)?.toInt() ?? 0);
    for (final pid in touched) {
      _apply(pid, localParts[pid]!);
      changed = true;
    }

    // 2. Send my changes.
    for (final pid in _projects.keys.toList()) {
      final pr = _proj(pid);
      final ps = _parts(pr);
      var p = _local(pid);
      if (p == null) {
        if (ps.isEmpty) continue;
        // Deleted here by mistake while still shared: bring it back from the last shared copy.
        _apply(pid, {
          for (final e in ps.entries)
            if ((e.value as Map)['d'] != null) e.key: copyJson((e.value as Map)['d']),
        });
        p = _local(pid)!;
        changed = true;
      }
      final lp = splitProject(p);
      var mine = false;
      for (final part in lp.keys.toList()) {
        for (var tries = 0; tries < 4; tries++) {
          final cur = ps[part] as Map?;
          if (cur != null && same(cur['d'], lp[part])) break;
          final out = await _api.rpc(s, 'dwf_push', {
            'p_project': pid,
            'p_part': part,
            'p_data': lp[part],
            'p_version': (cur?['v'] as num?)?.toInt() ?? 0,
            'p_deleted': false,
          });
          final o = out is Map ? out : const {};
          if (o['ok'] == true) {
            ps[part] = {'v': (o['version'] as num).toInt(), 'd': copyJson(lp[part])};
            break;
          }
          final remote = o['deleted'] == true ? absent : o['data'];
          final merged = merge(cur == null ? absent : (cur['d'] ?? absent), lp[part], remote);
          ps[part] = {'v': (o['version'] as num).toInt(), 'd': o['deleted'] == true ? null : o['data']};
          mine = true;
          if (identical(merged, absent)) {
            lp.remove(part);
            break;
          }
          lp[part] = merged;
        }
      }
      for (final part in ps.keys.toList()) {
        final cur = ps[part] as Map;
        if (lp.containsKey(part) || cur['d'] == null) continue;
        final out = await _api.rpc(s, 'dwf_push', {
          'p_project': pid,
          'p_part': part,
          'p_data': null,
          'p_version': (cur['v'] as num).toInt(),
          'p_deleted': true,
        });
        final o = out is Map ? out : const {};
        if (o['ok'] == true) {
          ps[part] = {'v': (o['version'] as num).toInt(), 'd': null};
        } else {
          // Someone changed that day while it was removed here: keep their copy.
          ps[part] = {'v': (o['version'] as num).toInt(), 'd': o['deleted'] == true ? null : o['data']};
          if (o['deleted'] != true) {
            lp[part] = copyJson(o['data']);
            mine = true;
          }
        }
      }
      if (mine) {
        _apply(pid, lp);
        changed = true;
      }

      // 3. Photos and documents.
      if (await _files(s, pid, pr, lp)) changed = true;
    }

    await _save();
    if (changed) {
      _applying = true;
      try {
        store().save();
      } finally {
        _applying = false;
      }
      changes.value++;
    }
  }

  /// Puts the pieces into the project on this device (or adds it, for a project joined just now).
  static void _apply(String pid, Map<String, Object?> parts) {
    final local = _local(pid);
    final n = joinParts(parts, local);
    if (local == null) {
      store().projects.insert(0, n);
    } else {
      copyProject(local, n);
    }
  }

  /// Sends photos that aren't online yet and fetches the ones missing here. True when files arrived.
  static Future<bool> _files(Session s, String pid, Map<String, dynamic> pr, Map<String, Object?> parts) async {
    final sent = <String>{for (final f in (pr['files'] as List?) ?? const []) '$f'};
    final missing = <String>{for (final f in (pr['missing'] as List?) ?? const []) '$f'};
    var got = false, work = 0;
    for (final name in filesIn(parts)) {
      if (work >= 20) break; // the next regular round does the rest
      final f = store().photoFile(name);
      if (await f.exists()) {
        if (sent.contains(name)) continue;
        work++;
        await _api.uploadFile(s, '$pid/$name', await f.readAsBytes());
        sent.add(name);
      } else {
        if (missing.contains(name) && Random().nextInt(10) != 0) continue; // not uploaded yet; check now and then
        work++;
        final bytes = await _api.downloadFile(s, '$pid/$name');
        if (bytes == null) {
          missing.add(name);
          continue;
        }
        await f.parent.create(recursive: true);
        await f.writeAsBytes(bytes);
        sent.add(name);
        missing.remove(name);
        got = true;
      }
    }
    pr['files'] = sent.toList();
    pr['missing'] = missing.toList();
    return got;
  }

  // ---------------------------------------------------------------- actions

  static Map<String, Object?> _me() => {'p_name': store().userName.trim(), 'p_phone': store().contactPhone.trim()};

  /// Shares one of your projects; returns its join code.
  static Future<String> share(Project p) async {
    final s = await Account.session();
    final r = await _api.rpc(s, 'dwf_share_project', {'p_project': p.id, 'p_title': p.name, ..._me()});
    await _load();
    final pr = _proj(p.id);
    final m = r is Map ? r : const {};
    pr['owner'] = m['owner'] == true;
    pr['code'] = '${m['code'] ?? ''}';
    pr['name'] = p.name;
    await _save();
    changes.value++;
    await sync();
    return '${m['code'] ?? ''}';
  }

  /// Joins the project with that code; returns its name once it's on this device.
  static Future<String> join(String code) async {
    final s = await Account.session();
    final r = await _api.rpc(s, 'dwf_join_project', {'p_code': code, ..._me()});
    final m = r is Map ? r : const {};
    await _load();
    final pr = _proj('${m['id']}');
    pr['name'] = '${m['name'] ?? ''}';
    pr['owner'] = m['owner'] == true;
    await _save();
    await sync();
    if (problem.value.isNotEmpty) throw AccountError('offline', problem.value);
    return '${m['name'] ?? ''}';
  }

  static Future<List<ProjectMember>> members(String projectId) async {
    final j = await _api.rpc(await Account.session(), 'dwf_project_members', {'p_project': projectId});
    return [
      if (j is List)
        for (final m in j)
          if (m is Map)
            ProjectMember(
              '${m['user_id']}',
              '${m['name'] ?? ''}',
              '${m['phone'] ?? ''}',
              '${m['email'] ?? ''}',
              m['owner'] == true,
              m['me'] == true,
            ),
    ];
  }

  /// Owner: a new join code; the old one stops working.
  static Future<String> newCode(String projectId) async {
    final j = await _api.rpc(await Account.session(), 'dwf_new_code', {'p_project': projectId});
    final code = '${(j is Map ? j['code'] : null) ?? ''}';
    await _load();
    _proj(projectId)['code'] = code;
    await _save();
    changes.value++;
    return code;
  }

  static Future<void> removeMember(String projectId, String userId) =>
      Account.session().then((s) => _api.rpc(s, 'dwf_remove_member', {'p_project': projectId, 'p_user': userId}));

  /// Leaves the project (the owner: stops sharing it). The copy on this device stays.
  static Future<void> leave(String projectId) async {
    await _api.rpc(await Account.session(), 'dwf_leave_project', {'p_project': projectId});
    await _load();
    (_state!['projects'] as Map).remove(projectId);
    await _save();
    changes.value++;
  }

  /// "K7PM4QXA" shown as "K7PM-4QXA".
  static String showCode(String c) => c.length == 8 ? '${c.substring(0, 4)}-${c.substring(4)}' : c;

  /// For tests.
  static void resetForTest() {
    stop();
    _state = null;
    _running = _again = _applying = false;
    problem.value = '';
  }
}
