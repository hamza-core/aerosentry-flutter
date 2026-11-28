import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/guard.dart';
import '../session.dart';

// Guard management: add a guard, suspend or re-activate, remove.
class GuardsScreen extends StatefulWidget {
  const GuardsScreen({super.key});

  @override
  State<GuardsScreen> createState() => _GuardsScreenState();
}

class _GuardsScreenState extends State<GuardsScreen> {
  List<GuardAccount> _guards = [];
  bool _loaded = false;
  String? _error;

  GuardService get _service => Session.container.guards;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _service.guards(Session.user!);
      if (mounted) setState(() { _guards = list; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
    if (mounted) setState(() => _loaded = true);
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() => _error = null);
    try {
      await work();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _add() async {
    final added = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const _AddGuardScreen()));
    if (added == true) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Guard Management')),
        body: SafeArea(
          child: ScreenBody(onRefresh: _load, children: [
            ErrorText(_error),
            if (_loaded && _guards.isEmpty) const EmptyCard(title: 'No guards yet', message: 'Add a guard so they can sign in and respond to incidents.'),
            if (_guards.isNotEmpty) FormCard(children: [for (final g in _guards) _row(g)]),
            const FootnoteText('A guard sees every property of yours, but not its address, and cannot change anything. Suspending a guard signs them out at once.'),
            PrimaryButton(title: 'Add Guard', onPressed: _add),
          ]),
        ),
      );

  Widget _row(GuardAccount g) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(g.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
            Text(g.email, style: TextStyle(fontSize: 13, color: context.colors.secondaryText)),
            Text(g.statusText, key: Key('status-${g.email}'), style: TextStyle(fontSize: 13, color: g.isSuspended ? context.colors.warning : context.colors.success)),
          ])),
          PopupMenuButton<String>(
            key: Key('menu-${g.email}'),
            onSelected: (v) async {
              if (v == 'toggle') {
                await _run(() => _service.setSuspended(!g.isSuspended, g.id));
              } else if (v == 'remove') {
                final ok = await confirm(context, title: 'Remove ${g.name}?', message: 'Their account will be deleted.', action: 'Remove', destructive: true);
                if (ok) await _run(() => _service.remove(g.id));
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'toggle', child: Text(g.isSuspended ? 'Re-activate' : 'Suspend')),
              const PopupMenuItem(value: 'remove', child: Text('Remove')),
            ],
          ),
        ]),
      );
}

class _AddGuardScreen extends StatefulWidget {
  const _AddGuardScreen();

  @override
  State<_AddGuardScreen> createState() => _AddGuardScreenState();
}

class _AddGuardScreenState extends State<_AddGuardScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; });
    try {
      await Session.container.guards.add(_name.text, _email.text, _password.text, Session.user!);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Add Guard')),
        body: SafeArea(
          child: ScreenBody(children: [
            FormCard(children: [
              LabeledFieldRow(label: 'Name', controller: _name, hint: 'Full name', fieldKey: const Key('guard-name')),
              LabeledFieldRow(label: 'Email', controller: _email, hint: 'guard@example.com', keyboard: TextInputType.emailAddress, fieldKey: const Key('guard-email')),
              LabeledFieldRow(label: 'Password', controller: _password, hint: 'At least 8 characters', obscure: true, fieldKey: const Key('guard-password')),
            ]),
            const FootnoteText('The guard signs in with this email and password. Give them access to every property you own.'),
            ErrorText(_error),
            PrimaryButton(title: 'Add Guard', loading: _busy, onPressed: _save),
          ]),
        ),
      );
}
