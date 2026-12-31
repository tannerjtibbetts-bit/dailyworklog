// Live sharing: merging two people's changes, and two devices sharing a project through a fake server.
import 'dart:convert';
import 'dart:io';

import 'package:dailyworklog/account/account.dart';
import 'package:dailyworklog/account/account_api.dart';
import 'package:dailyworklog/data/models.dart';
import 'package:dailyworklog/data/store.dart';
import 'package:dailyworklog/share/live_sync.dart';
import 'package:dailyworklog/share/merge.dart';
import 'package:dailyworklog/share/project_parts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'account_test.dart' show FakeServer, SocketExceptionLike;

/// sharing.sql in memory, on top of the account fake.
class FakeShare {
  final FakeServer acc;
  final shared = <String, Map<String, Object?>>{}; // id -> {owner, name, code}
  final members = <String, Map<String, Map<String, Object?>>>{}; // id -> user -> info
  final parts = <String, Map<String, Map<String, Object?>>>{}; // id -> part -> {data, version, deleted, seq}
  final files = <String, List<int>>{};
  var seq = 0, codes = 0;

  FakeShare(this.acc);

  String? _who(http.BaseRequest r) {
    final a = r.headers['Authorization'] ?? '';
    return a.startsWith('Bearer tok-') ? a.substring('Bearer tok-'.length) : null;
  }

  Future<http.Response> _forward(http.Request r) => acc.client
      .send(
        http.Request(r.method, r.url)
          ..headers.addAll(r.headers)
          ..bodyBytes = r.bodyBytes,
      )
      .then(http.Response.fromStream);

  late final client = MockClient((r) async {
    if (acc.offline) throw const SocketExceptionLike();
    final path = r.url.path;
    final who = _who(r);
    http.Response ok(Object? j) => http.Response(jsonEncode(j), 200);
    http.Response err(String m) => http.Response(jsonEncode({'message': m}), 400);
    if (path.startsWith('/storage/v1/object/')) {
      final key = path.split('/project-files/').last;
      final pid = key.split('/').first;
      if (members[pid]?[who] == null) return http.Response('{"message":"denied"}', 403);
      if (r.method == 'POST') {
        files[key] = r.bodyBytes;
        return ok({});
      }
      final f = files[key];
      return f == null ? http.Response('{"message":"not found"}', 400) : http.Response.bytes(f, 200);
    }
    if (!path.startsWith('/rest/v1/rpc/dwf_') || who == null) return _forward(r);
    final b = r.body.isEmpty ? <String, Object?>{} : jsonDecode(r.body) as Map<String, Object?>;
    final name = path.substring('/rest/v1/rpc/'.length);
    bool member(String pid) => members[pid]?.containsKey(who) ?? false;
    void join(String pid) => (members[pid] ??= {})[who] = {'name': b['p_name'], 'phone': b['p_phone']};
    switch (name) {
      case 'dwf_share_project':
        final pid = b['p_project'] as String;
        final sp = shared[pid];
        if (sp != null && sp['owner'] != who) return err('taken');
        shared[pid] ??= {'owner': who, 'name': b['p_title'], 'code': 'CODE${codes++}AB'};
        join(pid);
        return ok({'id': pid, 'owner': true, 'code': shared[pid]!['code']});
      case 'dwf_join_project':
        final code = (b['p_code'] as String).toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
        final e = shared.entries.where((e) => e.value['code'] == code).firstOrNull;
        if (e == null) return err('bad_code');
        join(e.key);
        return ok({'id': e.key, 'name': e.value['name'], 'owner': false});
      case 'dwf_update_me':
        return ok(null);
      case 'dwf_push':
        final pid = b['p_project'] as String, part = b['p_part'] as String;
        if (!member(pid)) return err('not_member');
        final m = parts[pid] ??= {};
        final cur = m[part];
        final v = (b['p_version'] as num?)?.toInt() ?? 0;
        if (cur != null && cur['version'] != v) {
          return ok({'ok': false, 'version': cur['version'], 'data': cur['data'], 'deleted': cur['deleted']});
        }
        m[part] = {
          'data': b['p_data'],
          'version': (cur == null ? 0 : cur['version'] as int) + 1,
          'deleted': b['p_deleted'] == true,
          'seq': ++seq,
        };
        return ok({'ok': true, 'version': m[part]!['version'], 'seq': seq});
      case 'dwf_pull':
        final since = (b['p_since'] as num).toInt();
        final fresh = [for (final x in (b['p_new'] as List?) ?? const []) '$x'];
        final mine = [
          for (final e in shared.entries)
            if (member(e.key)) e.key,
        ];
        return ok({
          'projects': [
            for (final pid in mine)
              {
                'id': pid,
                'name': shared[pid]!['name'],
                'owner': shared[pid]!['owner'] == who,
                'code': shared[pid]!['owner'] == who ? shared[pid]!['code'] : null,
              },
          ],
          'parts': [
            for (final pid in mine)
              for (final e in (parts[pid] ?? {}).entries)
                if ((e.value['seq'] as int) > since || fresh.contains(pid)) {'project': pid, 'part': e.key, ...e.value},
          ],
          'seq': seq,
        });
      case 'dwf_project_members':
        final pid = b['p_project'] as String;
        return ok([
          for (final e in members[pid]!.entries)
            {
              'user_id': e.key,
              'name': e.value['name'],
              'phone': e.value['phone'],
              'email': e.key,
              'owner': shared[pid]!['owner'] == e.key,
              'me': e.key == who,
            },
        ]);
      case 'dwf_new_code':
        final pid = b['p_project'] as String;
        if (shared[pid]!['owner'] != who) return err('not_owner');
        shared[pid]!['code'] = 'NEW${codes++}CODE';
        return ok({'code': shared[pid]!['code']});
      case 'dwf_remove_member':
        members[b['p_project']]!.remove(b['p_user']);
        return http.Response('', 204);
      case 'dwf_leave_project':
        final pid = b['p_project'] as String;
        if (shared[pid]?['owner'] == who) {
          shared.remove(pid);
          members.remove(pid);
          parts.remove(pid);
        } else {
          members[pid]?.remove(who);
        }
        return http.Response('', 204);
    }
    return _forward(r);
  });
}

class Device {
  final Store store;
  final MemoryAccountStore acc = MemoryAccountStore();
  Device(this.store);
}

void main() {
  group('merge', () {
    test('different things changed: both kept', () {
      final base = {
        'name': 'A',
        'location': 'X',
        'crew': ['Al'],
      };
      final mine = {
        'name': 'B',
        'location': 'X',
        'crew': ['Al', 'Bo'],
      };
      final theirs = {
        'name': 'A',
        'location': 'Y',
        'crew': ['Cy', 'Al'],
      };
      expect(merge(base, mine, theirs), {
        'name': 'B',
        'location': 'Y',
        'crew': ['Cy', 'Al', 'Bo'],
      });
    });

    test('lists of things with ids: added, removed and changed on both sides', () {
      final base = [
        {'id': '1', 'name': 'Pump', 'done': false},
        {'id': '2', 'name': 'Valve', 'done': false},
      ];
      final mine = [
        {'id': '1', 'name': 'Pump', 'done': true},
        {'id': '3', 'name': 'Crane', 'done': false},
      ];
      final theirs = [
        {'id': '1', 'name': 'Pump 4', 'done': false},
        {'id': '2', 'name': 'Valve', 'done': false},
        {'id': '4', 'name': 'Scaffold', 'done': false},
      ];
      expect(merge(base, mine, theirs), [
        {'id': '1', 'name': 'Pump 4', 'done': true},
        {'id': '3', 'name': 'Crane', 'done': false},
        {'id': '4', 'name': 'Scaffold', 'done': false},
      ]);
    });

    test('same thing changed on both: mine wins; removed vs changed: the change stays', () {
      expect(merge({'a': 1}, {'a': 2}, {'a': 3}), {'a': 2});
      final base = [
        {'id': '1', 'n': 'x'},
      ];
      expect(
        merge(base, <Object>[], [
          {'id': '1', 'n': 'y'},
        ]),
        [
          {'id': '1', 'n': 'y'},
        ],
      );
      expect(merge(base, <Object>[], base), <Object>[]);
    });
  });

  test('pieces: crew phones and Employee numbers are shared, only for people on the crew', () {
    final p = Project()
      ..name = 'Plant A'
      ..crew = ['Al']
      ..phones = {'Al': '5065550100', 'Old Bill': '5065550999'}
      ..employeeNumbers = {'Al': '30016159'}
      ..assignTexts = {'Al', 'Old Bill'};
    p.logs.add(DailyLog()..date = '2026-12-31');
    final parts = splitProject(p);
    final text = jsonEncode(parts);
    expect(text, contains('5065550100'));
    expect(text, isNot(contains('5065550999'))); // not on this project's crew
    expect(text, contains('30016159'));
    expect(parts.keys, containsAll([headPart, logPart(p.logs.first.id)]));
    final back = joinParts(jsonDecode(text) as Map<String, Object?>, p);
    expect(back.name, 'Plant A');
    expect(back.logs.single.date, '2026-12-31');
    expect(back.phones['Al'], '5065550100');
    expect(back.employeeNumbers['Al'], '30016159');
    expect(back.phones['Old Bill'], '5065550999'); // kept on this device
    final elsewhere = joinParts(jsonDecode(text) as Map<String, Object?>, null);
    expect(elsewhere.phones['Al'], '5065550100'); // the crew's numbers reach everyone in the project
    expect(elsewhere.employeeNumbers['Al'], '30016159');
    expect(elsewhere.phones.containsKey('Old Bill'), isFalse);
    expect(elsewhere.assignTexts, {'Al'}); // the foreman's choice of who gets texted reaches everyone
    expect(back.assignTexts, {'Al', 'Old Bill'});
  });

  group('two devices', () {
    late FakeServer acc;
    late FakeShare server;
    late Device a, b;

    Future<void> use(Device d) async {
      Account.store = d.acc;
      Account.resetForTest();
      LiveSync.resetForTest();
      LiveSync.store = () => d.store;
      Store.instance = d.store;
    }

    setUp(() async {
      acc = FakeServer()..approval = 'crew2027';
      server = FakeShare(acc);
      Account.enabled = true;
      Account.api = AccountApi(client: server.client, url: 'https://x.supabase.co', key: 'k');
      a = Device(await Store.open(Directory.systemTemp.createTempSync('devA')));
      b = Device(await Store.open(Directory.systemTemp.createTempSync('devB')));
      await use(a);
      await Account.createAccount('boss@example.com', '');
      await Account.setPassword('bosspass99');
      a.store.userName = 'Tanner';
      await use(b);
      await Account.createAccount('crew@x.com', 'crew2027', name: 'Sam');
      await Account.setPassword('mypassword1');
      b.store.userName = 'Sam';
    });

    tearDown(() {
      Account.enabled = false;
      LiveSync.resetForTest();
    });

    test('share, join, edit on both, photos, members, new code, leave', () async {
      await use(a);
      final p = Project()
        ..name = 'Plant A'
        ..crew = ['Al']
        ..phones = {'Al': '5065550100'}
        ..employeeNumbers = {'Al': '30016159'};
      final day = DailyLog()..date = '2026-12-31';
      day.tasks.add(Task()..title = 'Pump 4');
      p.logs.add(day);
      a.store.projects.add(p);
      a.store.photoFile('pic1.jpg').writeAsBytesSync([1, 2, 3]);
      day.tasks.first.photos.add(Photo()..file = 'pic1.jpg');
      final code = await LiveSync.share(p);
      expect(code, isNotEmpty);
      expect(LiveSync.info(p.id)!.owner, isTrue);
      expect(server.files['${p.id}/pic1.jpg'], [1, 2, 3]);
      expect(jsonEncode(server.parts), contains('5065550100'));
      expect(jsonEncode(server.parts), contains('30016159'));

      // Sam joins with the code (typed in small letters with a dash).
      await use(b);
      await expectLater(LiveSync.join('nope'), throwsA(isA<AccountError>()));
      final name = await LiveSync.join(LiveSync.showCode(code).toLowerCase());
      expect(name, 'Plant A');
      final pb = b.store.projects.single;
      expect(pb.id, p.id);
      expect(pb.logs.single.tasks.single.title, 'Pump 4');
      expect(pb.phones['Al'], '5065550100');
      expect(pb.employeeNumbers['Al'], '30016159');
      expect(b.store.photoFile('pic1.jpg').readAsBytesSync(), [1, 2, 3]);
      expect(LiveSync.info(p.id)!.owner, isFalse);

      // Both change the same day at the same time: different fields, both kept.
      pb.logs.single.tasks.single.done = true;
      pb.logs.single.tasks.add(Task()..title = 'Valve');
      await LiveSync.sync();
      await use(a);
      p.logs.single.tasks.single.title = 'Pump 4B';
      p.location = 'Gate 3';
      await LiveSync.sync();
      final t = p.logs.single.tasks;
      expect(t.map((x) => x.title), ['Pump 4B', 'Valve']);
      expect(t.first.done, isTrue);
      expect(p.location, 'Gate 3');
      expect(p.employeeNumbers['Al'], '30016159');

      // Sam adds a crew member's number: Tanner gets it.
      await use(b);
      pb.crew.add('Bo');
      pb.phones['Bo'] = '5065550111';
      await LiveSync.sync();
      await use(a);
      await LiveSync.sync();
      expect(p.crew, contains('Bo'));
      expect(p.phones['Bo'], '5065550111');
      expect(p.phones['Al'], '5065550100');

      await use(b);
      await LiveSync.sync();
      expect(pb.logs.single.tasks.first.title, 'Pump 4B');
      expect(pb.location, 'Gate 3');

      // A new day added by Sam shows up for Tanner; a day removed by Tanner goes for Sam.
      pb.logs.add(DailyLog()..date = '2027-01-02');
      await LiveSync.sync();
      await use(a);
      await LiveSync.sync();
      expect(p.logs.map((l) => l.date), containsAll(['2026-12-31', '2027-01-02']));
      p.logs.removeWhere((l) => l.date == '2026-12-31');
      await LiveSync.sync();
      await use(b);
      await LiveSync.sync();
      expect(pb.logs.map((l) => l.date), ['2027-01-02']);

      // Members, new code, leaving.
      final ms = await LiveSync.members(p.id);
      expect(ms.map((m) => m.name), containsAll(['Tanner', 'Sam']));
      expect(ms.firstWhere((m) => m.me).name, 'Sam');
      await expectLater(LiveSync.newCode(p.id), throwsA(isA<AccountError>()));
      await LiveSync.leave(p.id);
      expect(LiveSync.isShared(p.id), isFalse);
      expect(b.store.projects, hasLength(1)); // the copy stays
      await use(a);
      final fresh = await LiveSync.newCode(p.id);
      expect(fresh, isNot(code));
      await LiveSync.sync();
      expect((await LiveSync.members(p.id)).map((m) => m.name), ['Tanner']);
    });

    test('no internet: changes wait and go later', () async {
      await use(a);
      final p = Project()..name = 'Plant B';
      a.store.projects.add(p);
      await LiveSync.share(p);
      acc.offline = true;
      p.location = 'North';
      await LiveSync.sync();
      expect(LiveSync.problem.value, contains('No internet'));
      acc.offline = false;
      await LiveSync.sync();
      expect(LiveSync.problem.value, isEmpty);
      expect((server.parts[p.id]![headPart]!['data'] as Map)['location'], 'North');
    });
  });
}
