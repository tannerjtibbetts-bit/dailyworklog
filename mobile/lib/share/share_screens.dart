// Live sharing screens: share a project (its join code), join one with a code, and the project's members.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../account/account.dart';
import '../account/account_api.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../ui/common.dart';
import '../ui/theme.dart';
import 'live_sync.dart';

/// "Join a project": asks for the code and brings the project onto this device.
Future<void> joinProjectDialog(BuildContext context) async {
  final code = TextEditingController();
  String? error;
  var busy = false;
  await showDialog<void>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Join a project'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Type the project code you were given by the person who shared the project.'),
            const SizedBox(height: 12),
            TextField(
              controller: code,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              style: const TextStyle(fontSize: 22, letterSpacing: 2),
              decoration: InputDecoration(labelText: 'Project code', hintText: 'K7PM-4QXA', errorText: error),
            ),
            if (busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          ],
        ),
        actions: [
          TextButton(onPressed: busy ? null : () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    if (code.text.replaceAll(RegExp('[^A-Za-z0-9]'), '').length < 6) {
                      return set(() => error = 'Type the whole code');
                    }
                    set(() {
                      busy = true;
                      error = null;
                    });
                    try {
                      final name = await LiveSync.join(code.text);
                      if (c.mounted) Navigator.pop(c);
                      if (context.mounted) toast(context, 'You joined ${name.isEmpty ? 'the project' : name}');
                    } catch (e) {
                      set(() {
                        busy = false;
                        error = e is AccountError && e.code == 'bad_code'
                            ? "That code doesn't match a project. Check it with the person who shared it "
                                  '(they may have made a new one).'
                            : Account.explain(e);
                      });
                    }
                  },
            child: const Text('Join'),
          ),
        ],
      ),
    ),
  );
}

/// A project's sharing: start sharing, the code (owner), members, leave.
class SharingScreen extends StatefulWidget {
  final String projectId;
  const SharingScreen({super.key, required this.projectId});

  @override
  State<SharingScreen> createState() => _SharingScreenState();
}

class _SharingScreenState extends State<SharingScreen> {
  List<ProjectMember>? _members;
  String? _error;
  bool _busy = false;

  Project? get _project {
    for (final p in Store.instance.projects) {
      if (p.id == widget.projectId) return p;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    LiveSync.changes.addListener(_changed);
    _load();
  }

  @override
  void dispose() {
    LiveSync.changes.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    if (!LiveSync.isShared(widget.projectId)) return;
    try {
      final m = await LiveSync.members(widget.projectId);
      if (mounted) setState(() => _members = m);
    } catch (e) {
      if (mounted) setState(() => _error = Account.explain(e));
    }
  }

  Future<void> _do(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await job();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = Account.explain(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = _project;
    final info = LiveSync.info(widget.projectId);
    return Scaffold(
      appBar: AppBar(title: Text(p == null ? 'Sharing' : 'Sharing: ${p.name}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!, style: const TextStyle(color: C.red, fontSize: 16)),
            ),
          if (info == null) ..._notShared(p) else ...[if (info.owner) ..._code(info), ..._memberList(info)],
        ],
      ),
    );
  }

  static const _h = TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: C.navy);
  static const _t = TextStyle(fontSize: 16, color: C.grey);

  List<Widget> _notShared(Project? p) => [
    const Text('Share this project', style: _h),
    const SizedBox(height: 6),
    const Text(
      'Sharing puts this project online so the people you give its project code to can work on it with you, '
      'on their phones and computers. Changes show up on everyone\'s device within seconds.',
      style: _t,
    ),
    const SizedBox(height: 8),
    const Text(
      'Shared: daily logs, fields, notes, photos, attendance, overtime, training, documents, sea cans, the '
      'yearly report, the report email list, and the crew list with each person\'s phone, Employee / BP / DISN '
      'numbers and whether they get a text when assigned (only people on this project\'s crew). '
      'Not shared: your Contacts tab.',
      style: _t,
    ),
    const SizedBox(height: 16),
    FilledButton.icon(
      onPressed: _busy || p == null
          ? null
          : () => _do(() async {
              await LiveSync.share(p);
            }),
      icon: const Icon(Icons.group_add_outlined),
      label: const Text('Share this project'),
    ),
  ];

  List<Widget> _code(SharedInfo info) {
    final code = LiveSync.showCode(info.code);
    return [
      const Text('Project code', style: _h),
      const SizedBox(height: 4),
      const Text('Give this code to the people who should join. Only you can see it.', style: _t),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: C.cardStroke),
        ),
        child: Center(
          child: SelectableText(
            code,
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold, letterSpacing: 4, color: C.navy),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              toast(context, 'Code copied');
            },
            icon: const Icon(Icons.copy),
            label: const Text('Copy code'),
          ),
          OutlinedButton.icon(
            onPressed: () => SharePlus.instance.share(
              ShareParams(
                text:
                    'Join my project "${_project?.name ?? ''}" in Daily Work Flow: tap "Join a project" and type '
                    'the code $code',
              ),
            ),
            icon: const Icon(Icons.send_outlined),
            label: const Text('Send code'),
          ),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => confirm(
                    context,
                    'Make a new code?',
                    'The old code stops working. People already in the project stay in.',
                    'New code',
                    () => _do(() async {
                      await LiveSync.newCode(widget.projectId);
                    }),
                  ),
            icon: const Icon(Icons.refresh),
            label: const Text('Make a new code'),
          ),
        ],
      ),
      const SizedBox(height: 24),
    ];
  }

  List<Widget> _memberList(SharedInfo info) => [
    Text('Members (${_members?.length ?? '…'})', style: _h),
    const Text('Everyone in this project, with the phone and email from their own profile.', style: _t),
    const SizedBox(height: 6),
    if (_members == null && _error == null)
      const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator()),
      ),
    for (final m in _members ?? const <ProjectMember>[])
      Card(
        child: ListTile(
          leading: Icon(m.owner ? Icons.star_outline : Icons.person_outline, color: C.deepBlue),
          title: Text('${m.name.isEmpty ? m.email : m.name}${m.me ? '  (you)' : ''}${m.owner ? '  · shared it' : ''}'),
          subtitle: Text([if (m.phone.isNotEmpty) m.phone, if (m.email.isNotEmpty) m.email].join('\n')),
          trailing: info.owner && !m.me
              ? IconButton(
                  tooltip: 'Remove from project',
                  icon: const Icon(Icons.person_remove_outlined, color: C.red),
                  onPressed: _busy
                      ? null
                      : () => confirm(
                          context,
                          'Remove ${m.name.isEmpty ? m.email : m.name}?',
                          'They leave this project and stop getting its changes. The copy on their device stays.',
                          'Remove',
                          () => _do(() => LiveSync.removeMember(widget.projectId, m.userId)),
                        ),
                )
              : null,
        ),
      ),
    const SizedBox(height: 24),
    OutlinedButton.icon(
      style: OutlinedButton.styleFrom(foregroundColor: C.red),
      onPressed: _busy
          ? null
          : () => confirm(
              context,
              info.owner ? 'Stop sharing this project?' : 'Leave this project?',
              info.owner
                  ? 'Everyone stops getting changes. Each person keeps the copy on their own device.'
                  : 'You stop getting its changes. The copy on this device stays.',
              info.owner ? 'Stop sharing' : 'Leave',
              () => _do(() => LiveSync.leave(widget.projectId)),
            ),
      icon: const Icon(Icons.logout),
      label: Text(info.owner ? 'Stop sharing this project' : 'Leave this project'),
    ),
  ];
}
