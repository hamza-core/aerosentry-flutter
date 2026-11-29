import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/guard.dart';
import '../session.dart';

// Guard management, laid out like the iOS app: the administrator, the guards (tap one for details), and the form to
// add another.
class GuardsScreen extends StatefulWidget {
  const GuardsScreen({super.key});

  @override
  State<GuardsScreen> createState() => _GuardsScreenState();
}

class _GuardsScreenState extends State<GuardsScreen> {
  List<GuardAccount> _guards = [];
  bool _loaded = false;
  bool _busy = false;
  String? _error;
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await Session.container.guards.guards(Session.user!);
      if (mounted) setState(() { _guards = list; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
    if (mounted) setState(() => _loaded = true);
  }

  Future<void> _add() async {
    setState(() { _busy = true; _error = null; });
    try {
      await Session.container.guards.add(_name.text, _email.text, _password.text, Session.user!);
      for (final c in [_name, _email, _password]) {
        c.clear();
      }
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final admin = Session.user!;
    final ready = _name.text.isNotEmpty && _email.text.isNotEmpty && _password.text.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Guard Management')),
      body: SafeArea(
        child: ScreenBody(onRefresh: _load, children: [
          const SectionHeader('Security administrators'),
          FormCard(children: [TwoLineRow(title: admin.name, subtitle: admin.email, trailing: Text('Administrator', style: TextStyle(color: context.colors.secondaryText)))]),
          const FootnoteText('Administrators configure the system. Guards monitor and close incidents.'),
          SectionHeader('Guards · ${_guards.length}'),
          if (_loaded && _guards.isEmpty) const EmptyCard(title: 'No guards yet', message: 'Add a guard below so they can sign in.'),
          if (_guards.isNotEmpty)
            FormCard(children: [
              for (final g in _guards)
                TwoLineRow(
                  key: Key('guard-${g.email}'),
                  title: g.name,
                  subtitle: g.email,
                  trailing: StatusDot(text: g.statusText, color: g.isSuspended ? context.colors.warning : context.colors.success),
                  chevron: true,
                  onTap: () async {
                    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => GuardDetailScreen(guard: g)));
                    await _load();
                  },
                ),
            ]),
          const SectionHeader('Add a guard'),
          FormCard(children: [
            LabeledFieldRow(label: 'Name', controller: _name, hint: 'Full name', onChanged: (_) => setState(() {}), fieldKey: const Key('guard-name')),
            LabeledFieldRow(label: 'Email', controller: _email, hint: 'guard@company.com', keyboard: TextInputType.emailAddress, onChanged: (_) => setState(() {}), fieldKey: const Key('guard-email')),
            LabeledFieldRow(label: 'Password', controller: _password, hint: 'At least 8 characters', obscure: true, onChanged: (_) => setState(() {}), fieldKey: const Key('guard-password')),
          ]),
          const FootnoteText('Type the password the guard will sign in with. They get access to your properties.'),
          ErrorText(_error),
          PrimaryButton(title: 'Add Guard', loading: _busy, onPressed: ready ? _add : null),
        ]),
      ),
    );
  }
}

// One guard: the account, suspending and removing.
class GuardDetailScreen extends StatefulWidget {
  const GuardDetailScreen({super.key, required this.guard});
  final GuardAccount guard;

  @override
  State<GuardDetailScreen> createState() => _GuardDetailScreenState();
}

class _GuardDetailScreenState extends State<GuardDetailScreen> {
  late bool _suspended = widget.guard.isSuspended;
  List<GuardPropertyAccess> _access = [];
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAccess();
  }

  Future<void> _loadAccess() async {
    try {
      final list = await Session.container.guards.propertyAccess(widget.guard.id);
      if (mounted) setState(() => _access = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _setAccess(GuardPropertyAccess item, bool allowed) async {
    setState(() { _saving = true; _error = null; });
    try {
      await Session.container.guards.setAccess(allowed, item.propertyId, widget.guard.id);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
    await _loadAccess(); // the switch shows what the server really has
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _toggle() async {
    final name = widget.guard.name;
    final ok = await confirm(context,
        title: _suspended ? 'Reactivate $name?' : 'Suspend $name?',
        message: _suspended ? 'They will be able to sign in again.' : 'They will be signed out and cannot sign in until reactivated.',
        action: _suspended ? 'Reactivate' : 'Suspend',
        destructive: !_suspended);
    if (!ok) return;
    try {
      await Session.container.guards.setSuspended(!_suspended, widget.guard.id);
      if (mounted) setState(() { _suspended = !_suspended; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _remove() async {
    final ok = await confirm(context, title: 'Remove ${widget.guard.name}?', message: 'The account is deleted. Their history stays in incident logs.', action: 'Remove', destructive: true);
    if (!ok) return;
    try {
      await Session.container.guards.remove(widget.guard.id);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.guard;
    Widget action(String title, Color color, VoidCallback onTap) =>
        InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), child: Text(title, style: TextStyle(fontSize: 16, color: color))));
    return Scaffold(
      appBar: AppBar(title: Text(g.name)),
      body: SafeArea(
        child: ScreenBody(children: [
          const SectionHeader('Account'),
          FormCard(children: [
            ValueRow(title: 'Name', value: g.name, chevron: false),
            ValueRow(title: 'Email', value: g.email, chevron: false),
            const ValueRow(title: 'Role', value: 'Guard', chevron: false),
            ValueRow(title: 'Status', value: _suspended ? 'Suspended' : 'Active', valueColor: _suspended ? context.colors.warning : context.colors.success, showDot: true, chevron: false),
          ]),
          const SectionHeader('Can see these properties'),
          if (_access.isNotEmpty)
            FormCard(children: [
              for (final a in _access)
                SwitchListTile(
                  key: Key('access-${a.name}'),
                  title: Text(a.name),
                  value: a.isAllowed,
                  onChanged: _saving ? null : (v) => _setAccess(a, v),
                ),
            ]),
          const SectionHeader('Access'),
          FormCard(children: [
            action(_suspended ? 'Reactivate guard' : 'Suspend guard', _suspended ? context.accent : context.colors.danger, _toggle),
            action('Remove guard', context.colors.danger, _remove),
          ]),
          const FootnoteText('Suspended guards cannot sign in. Their history stays in incident logs.'),
          ErrorText(_error),
        ]),
      ),
    );
  }
}
