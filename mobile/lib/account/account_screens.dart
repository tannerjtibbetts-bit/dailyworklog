// The account screens: sign in, create an account with the approval password, choose your password,
// renew, forgot password; the Account menu (change password, sign out, delete account) and Admin.
import 'package:flutter/material.dart';

import '../access/access_ui.dart';
import '../data/store.dart';
import '../support/support_screens.dart';
import '../ui/common.dart';
import '../ui/theme.dart';
import '../screens/projects_screen.dart' show validEmail;
import 'account.dart';

/// Opens the app once the account is in order; [then] is the next step (PIN, or straight to Projects).
class AccountScreen extends StatefulWidget {
  final AccountNeed need;
  final void Function(BuildContext context) then;

  const AccountScreen({super.key, required this.need, required this.then});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

enum _Mode { signIn, create, forgotEmail, forgotCode }

class _AccountScreenState extends State<AccountScreen> {
  late AccountNeed _need = widget.need;
  _Mode _mode = _Mode.signIn;
  bool _busy = false;
  String? _error;

  final _email = TextEditingController();
  final _password = TextEditingController();
  final _again = TextEditingController();
  final _approval = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    try {
      _name.text = Store.instance.userName;
      _phone.text = Store.instance.contactPhone;
      _email.text = Store.instance.userEmail;
    } catch (_) {}
    if (Account.email.isNotEmpty) _email.text = Account.email;
  }

  @override
  void dispose() {
    for (final c in [_email, _password, _again, _approval, _name, _phone, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<AccountNeed?> Function() job) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final n = await job();
      if (!mounted) return;
      if (n == AccountNeed.ok) {
        widget.then(context);
        return;
      }
      if (n != null) {
        _password.clear();
        _again.clear();
        _approval.clear();
        _need = n;
      }
    } catch (e) {
      if (mounted) _error = Account.explain(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  /// The two new-password boxes match and are long enough; else shows why and returns null.
  String? _newPassword() {
    final p = _password.text;
    if (p.length < 8) {
      setState(() => _error = 'Choose a password with at least 8 letters or numbers.');
      return null;
    }
    if (p != _again.text) {
      setState(() => _error = "The two passwords don't match.");
      return null;
    }
    return p;
  }

  bool _emailOk() {
    if (validEmail(_email.text)) return true;
    setState(() => _error = 'Enter your email address.');
    return false;
  }

  Future<void> _signOut() async {
    await Account.signOut();
    if (mounted) {
      setState(() {
        _need = AccountNeed.signIn;
        _mode = _Mode.signIn;
        _error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_need) {
      AccountNeed.signIn => switch (_mode) {
        _Mode.signIn => _signInBody(),
        _Mode.create => _createBody(),
        _Mode.forgotEmail => _forgotEmailBody(),
        _Mode.forgotCode => _forgotCodeBody(),
      },
      AccountNeed.approval => _approvalBody(),
      AccountNeed.renew => _renewBody(),
      AccountNeed.removed => _removedBody(),
      AccountNeed.setPassword => _setPasswordBody(),
      AccountNeed.offline => _offlineBody(),
      AccountNeed.ok => <Widget>[],
    };
    return accessPage([
      ...body,
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            _error!,
            style: const TextStyle(color: C.red, fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
      if (_busy)
        const Padding(
          padding: EdgeInsets.only(top: 16),
          child: Center(child: CircularProgressIndicator()),
        ),
      const Padding(
        padding: EdgeInsets.only(top: 24),
        child: Center(child: SupportButton()),
      ),
      accessCredit(),
    ]);
  }

  Widget _button(String label, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: SizedBox(
      height: 54,
      child: FilledButton(
        onPressed: _busy ? null : onTap,
        child: Text(label, style: const TextStyle(fontSize: 18)),
      ),
    ),
  );

  Widget _link(String label, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: TextButton(
      onPressed: _busy ? null : onTap,
      child: Text(label, style: const TextStyle(fontSize: 16)),
    ),
  );

  Widget _gap() => const SizedBox(height: 12);

  List<Widget> _signInBody() => [
    accessTitle('Sign in'),
    accessPara('Sign in with your Daily Work Flow account. The same account works on your phone and computer.'),
    accessInput(_email, 'Email', keyboard: TextInputType.emailAddress),
    _gap(),
    accessInput(_password, 'Password', obscure: true),
    _button('Sign in', () {
      if (!_emailOk()) return;
      _run(() => Account.signIn(_email.text, _password.text));
    }),
    _link(
      'Forgot password?',
      () => setState(() {
        _mode = _Mode.forgotEmail;
        _error = null;
      }),
    ),
    accessHeading('New here?'),
    accessPara('Ask the admin for the approval password, then create your account.'),
    _link(
      'Create an account',
      () => setState(() {
        _mode = _Mode.create;
        _error = null;
      }),
    ),
  ];

  List<Widget> _createBody() => [
    accessTitle('Create an account'),
    accessPara(
      'Fill in your details and the approval password the admin gave you. '
      'Next, you choose your own password.',
    ),
    accessInput(_name, 'Your name', caps: TextCapitalization.words),
    _gap(),
    accessInput(_phone, 'Your phone number', keyboard: TextInputType.phone),
    _gap(),
    accessInput(_email, 'Email', keyboard: TextInputType.emailAddress),
    _gap(),
    accessInput(_approval, 'Approval password', obscure: true),
    _button('Create account', () {
      if (_name.text.trim().isEmpty) {
        setState(() => _error = 'Enter your name.');
        return;
      }
      if (!_emailOk()) return;
      _keepProfile();
      _run(() => Account.createAccount(_email.text, _approval.text, name: _name.text, phone: _phone.text));
    }),
    _link(
      'I already have an account: Sign in',
      () => setState(() {
        _mode = _Mode.signIn;
        _error = null;
      }),
    ),
  ];

  /// The name, phone and email typed here also fill in your profile, if it's empty.
  void _keepProfile() {
    try {
      final s = Store.instance;
      var changed = false;
      if (s.userName.isEmpty && _name.text.trim().isNotEmpty) {
        s.userName = _name.text.trim();
        changed = true;
      }
      if (s.contactPhone.isEmpty && _phone.text.trim().isNotEmpty) {
        s.contactPhone = _phone.text.trim();
        changed = true;
      }
      if (s.userEmail.isEmpty && validEmail(_email.text)) {
        s.userEmail = _email.text.trim();
        changed = true;
      }
      if (changed) s.save();
    } catch (_) {}
  }

  List<Widget> _forgotEmailBody() => [
    accessTitle('Forgot password'),
    accessPara('Type your email. We send you a code to set a new password.'),
    accessInput(_email, 'Email', keyboard: TextInputType.emailAddress),
    _button('Send code', () {
      if (!_emailOk()) return;
      _run(() async {
        await Account.sendResetCode(_email.text);
        _mode = _Mode.forgotCode;
        return null;
      });
    }),
    _link(
      'Back to Sign in',
      () => setState(() {
        _mode = _Mode.signIn;
        _error = null;
      }),
    ),
  ];

  List<Widget> _forgotCodeBody() => [
    accessTitle('Set a new password'),
    accessPara('Check your email for the code (also look in Junk or Spam), then choose a new password.'),
    accessInput(_code, 'Code from the email', keyboard: TextInputType.number),
    _gap(),
    accessInput(_password, 'New password', obscure: true),
    _gap(),
    accessInput(_again, 'New password again', obscure: true),
    _button('Set new password', () {
      final p = _newPassword();
      if (p == null) return;
      _run(() => Account.resetPassword(_email.text, _code.text, p));
    }),
    _link(
      'Send the code again',
      () => setState(() {
        _mode = _Mode.forgotEmail;
        _error = null;
      }),
    ),
  ];

  List<Widget> _approvalBody() => [
    accessTitle('Approval password'),
    accessPara(
      'Your account (${Account.email}) is not approved yet. '
      'Enter the approval password the admin gave you.',
    ),
    accessInput(_approval, 'Approval password', obscure: true),
    _button(
      'Continue',
      () => _run(() async {
        if (_approval.text.isEmpty) return Account.need(); // the admin needs none
        await Account.redeem(_approval.text, name: _name.text, phone: _phone.text);
        return Account.need();
      }),
    ),
    _link('Sign out', _signOut),
  ];

  List<Widget> _renewBody() => [
    accessTitle('Renew your approval'),
    accessPara(
      'Your approval has run out. Ask the admin for the current approval password, '
      'enter it, and choose a new password for your account.',
    ),
    accessInput(_approval, 'Current approval password', obscure: true),
    _gap(),
    accessInput(_password, 'New password', obscure: true),
    _gap(),
    accessInput(_again, 'New password again', obscure: true),
    _button('Renew', () {
      final p = _newPassword();
      if (p == null) return;
      _run(() async {
        await Account.renew(_approval.text, p);
        return Account.need();
      });
    }),
    _link('Sign out', _signOut),
  ];

  List<Widget> _removedBody() => [
    accessTitle('Approval removed'),
    accessPara('The admin removed the approval for ${Account.email}. Ask the admin if you need it back.'),
    _button('Try again', () => _run(Account.need)),
    _link('Sign out', _signOut),
  ];

  List<Widget> _setPasswordBody() => [
    accessTitle('Choose your password'),
    accessPara(
      "You're approved. Now choose your own password for your account (${Account.email}). "
      'You sign in with it on your other phones and computers.',
    ),
    accessInput(_password, 'New password', obscure: true),
    _gap(),
    accessInput(_again, 'New password again', obscure: true),
    _button('Save password', () {
      final p = _newPassword();
      if (p == null) return;
      _run(() async {
        await Account.setPassword(p);
        return Account.need();
      });
    }),
  ];

  List<Widget> _offlineBody() => [
    accessTitle('No internet'),
    accessPara(
      'The app needs the internet to check your account. Connect to Wi-Fi or mobile data, '
      'then tap "Try again". After that, the app also opens without internet.',
    ),
    _button('Try again', () => _run(Account.need)),
    _link('Sign out', _signOut),
  ];
}

/// Checks the account, then runs [then] (the PIN step or Projects).
Future<void> accountGate(BuildContext context, void Function(BuildContext context) then) async {
  final n = await Account.need();
  if (!context.mounted) return;
  if (n == AccountNeed.ok) {
    then(context);
    return;
  }
  await Navigator.of(context).pushReplacement(
    MaterialPageRoute(
      builder: (_) => AccountScreen(need: n, then: then),
    ),
  );
}

/// The warning shown at the top of Projects: approval running out, or (admin) the approval password.
Widget accountBanner(BuildContext context, VoidCallback openAdmin) {
  final st = Account.status;
  if (!Account.enabled || st == null) return const SizedBox.shrink();
  final admin = st.adminWarning();
  final w = admin ?? st.memberWarning();
  if (w == null) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
    child: Material(
      color: const Color(0xFFFFF5D1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFEED98C)),
      ),
      child: ListTile(
        leading: const Icon(Icons.event_busy, color: Color(0xFF8A6D00)),
        title: Text(w, style: const TextStyle(fontSize: 15, color: C.text)),
        trailing: admin != null ? const Icon(Icons.chevron_right) : null,
        onTap: admin != null ? openAdmin : null,
      ),
    ),
  );
}

/// Account in the profile's More… menu: change password, sign out, delete the account.
Future<void> accountMenu(BuildContext context, VoidCallback signedOut) => menu(context, Account.email, [
  SheetItem(Icons.password, 'Change my password', () => _changePassword(context)),
  SheetItem(Icons.logout, 'Sign out of my account', () async {
    await Account.signOut();
    signedOut();
  }),
  SheetItem(Icons.person_remove_outlined, 'Delete my account', () => _deleteAccount(context, signedOut), danger: true),
]);

Future<void> _changePassword(BuildContext context) async {
  final a = TextEditingController(), b = TextEditingController();
  String? error;
  await showDialog<void>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Change my password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: a,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'New password'),
            ),
            TextField(
              controller: b,
              obscureText: true,
              decoration: InputDecoration(labelText: 'New password again', errorText: error),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              if (a.text.length < 8) return set(() => error = 'At least 8 letters or numbers');
              if (a.text != b.text) return set(() => error = "The two don't match");
              try {
                await Account.setPassword(a.text);
                if (c.mounted) Navigator.pop(c);
                if (context.mounted) toast(context, 'Password changed');
              } catch (e) {
                set(() => error = Account.explain(e));
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _deleteAccount(BuildContext context, VoidCallback signedOut) => confirm(
  context,
  'Delete my account?',
  'Your account (${Account.email}) and its approval are deleted. Your projects on this device stay. '
      'To use the app again you need a new account and the approval password.',
  'Delete',
  () async {
    try {
      await Account.deleteAccount();
      signedOut();
    } catch (e) {
      if (context.mounted) toast(context, Account.explain(e), long: true);
    }
  },
);

/// Admin: the approval password, how long new memberships last, and everyone's renewal dates.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  List<Member>? _members;
  int _years = 1;
  String? _error;
  bool _busy = false;
  final _password = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await Account.refreshStatus();
      final m = await Account.members();
      final y = await Account.defaultYears();
      if (mounted) {
        setState(() {
          _members = m;
          _years = y;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = Account.explain(e));
    }
  }

  Future<void> _do(Future<void> Function() job, [String? done]) async {
    setState(() => _busy = true);
    try {
      await job();
      await _load();
      if (mounted && done != null) toast(context, done);
    } catch (e) {
      if (mounted) toast(context, Account.explain(e), long: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  static String _day(DateTime? d) {
    if (d == null) return '-';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${m[d.month - 1]} ${d.day}, ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final st = Account.status;
    final pw = st?.passwordExpiresAt;
    final pwOk = pw != null && pw.isAfter(DateTime.now());
    final warn = st?.adminWarning();
    return Scaffold(
      appBar: AppBar(title: const Text('Admin')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          if (_error != null) Text(_error!, style: const TextStyle(color: C.red, fontSize: 16)),
          if (warn != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(warn, style: const TextStyle(color: Color(0xFF8A6D00), fontSize: 16)),
            ),
          const Text(
            'Approval password',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: C.navy),
          ),
          const SizedBox(height: 4),
          Text(
            pwOk
                ? 'The current approval password works until ${_day(pw)}. A new one lasts 1 year; the old one stops '
                      'working straight away.'
                : 'There is no working approval password. Set one so people can join.',
            style: const TextStyle(fontSize: 16, color: C.grey),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _password,
            decoration: const InputDecoration(labelText: 'New approval password (at least 6)'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy
                ? null
                : () {
                    final p = _password.text.trim();
                    if (p.length < 6) {
                      toast(context, 'At least 6 letters or numbers');
                      return;
                    }
                    _do(() => Account.setApprovalPassword(p), 'Approval password set').then((_) => _password.clear());
                  },
            child: const Text('Set new approval password'),
          ),
          const SizedBox(height: 22),
          const Text(
            'New members are approved for',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: C.navy),
          ),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 1, label: Text('1 year')),
              ButtonSegment(value: 2, label: Text('2 years')),
            ],
            selected: {_years},
            onSelectionChanged: _busy ? null : (s) => _do(() => Account.setDefaultYears(s.first)),
          ),
          const SizedBox(height: 22),
          Text(
            'Members (${_members?.length ?? 0})',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: C.navy),
          ),
          const Text(
            'Tap someone to change 1 or 2 years, or to remove their approval.',
            style: TextStyle(fontSize: 15, color: C.grey),
          ),
          if (_members == null && _error == null)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
          for (final m in _members ?? const <Member>[]) _memberTile(m),
        ],
      ),
    );
  }

  Widget _memberTile(Member m) {
    final expired = m.expiresAt != null && !m.expiresAt!.isAfter(DateTime.now());
    final status = m.removed
        ? 'Approval removed'
        : '${expired ? 'Ran out' : 'Renews'} ${_day(m.expiresAt)} · ${m.years} year${m.years == 2 ? 's' : ''}';
    return Card(
      child: ListTile(
        title: Text(m.name.isEmpty ? m.email : m.name + (m.admin ? '  (admin)' : '')),
        subtitle: Text(
          [
            if (m.name.isNotEmpty) m.email,
            if (m.phone.isNotEmpty) m.phone,
            'Member since ${_day(m.startedAt)}',
            status,
          ].join('\n'),
        ),
        isThreeLine: true,
        onTap: _busy
            ? null
            : () => menu(context, m.name.isEmpty ? m.email : m.name, [
                SheetItem(Icons.looks_one_outlined, '1 year', () => _do(() => Account.setYears(m.userId, 1))),
                SheetItem(Icons.looks_two_outlined, '2 years', () => _do(() => Account.setYears(m.userId, 2))),
                if (!m.admin)
                  m.removed
                      ? SheetItem(
                          Icons.how_to_reg,
                          'Give approval back',
                          () => _do(() => Account.setRemoved(m.userId, false), 'Approval given back'),
                        )
                      : SheetItem(
                          Icons.block,
                          'Remove approval',
                          () => _do(() => Account.setRemoved(m.userId, true), 'Approval removed'),
                          danger: true,
                        ),
              ]),
      ),
    );
  }
}
