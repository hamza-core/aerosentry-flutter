import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/local_settings.dart';
import '../../main.dart' show AeroSentryApp, RootGate;
import '../people/people_screens.dart';
import '../session.dart';
import 'guards_screen.dart';
import 'preferences_screens.dart';
import 'properties_screen.dart';
import 'response_screen.dart';

// The Settings hub, laid out like the iOS app. Administrators see everything; guards only see their own options.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int? _guards;
  int? _people;
  bool? _watching;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // The small numbers on the rows. A row without its number is still usable.
  Future<void> _load() async {
    final property = Session.property!;
    final c = Session.container;
    try {
      final walls = await c.perimeter.walls(property);
      if (mounted) setState(() => _watching = walls.isNotEmpty && walls.every((w) => w.detectionEnabled));
    } catch (_) {}
    if (!Session.user!.isAdmin) return;
    try {
      final guards = await c.guards.guards(Session.user!);
      if (mounted) setState(() => _guards = guards.length);
    } catch (_) {}
    try {
      final people = await c.people.people(property);
      if (mounted) setState(() => _people = people.length);
    } catch (_) {}
  }

  Future<void> _push(Widget screen) async {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted && Session.property != null) {
      setState(() {});
      await _load();
    }
  }

  Future<void> _signOut() async {
    Navigator.of(context).popUntil((r) => r.isFirst);
    await Session.signOut();
    RootGate.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final user = Session.user!;
    final property = Session.property!;
    final isAdmin = user.isAdmin;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ScreenBody(children: [
          Column(children: [
            const AppLogo(size: 110),
            const SizedBox(height: 6),
            const Text('Aerosentry', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            Text('Version 1.0 · Autonomous perimeter response', style: TextStyle(fontSize: 13, color: context.colors.secondaryText)),
          ]),
          const SectionHeader('Property'),
          FormCard(children: [
            TwoLineRow(title: property.name, subtitle: property.address, chevron: isAdmin, onTap: isAdmin ? () => _push(const PropertiesScreen()) : null),
          ]),
          const SectionHeader('Response'),
          FormCard(children: [
            ValueRow(title: 'Automatic Response', value: _watching == null ? '…' : (_watching! ? 'Enabled' : 'Not activated'), onTap: () => _push(const AutomaticResponseScreen())),
            ValueRow(title: 'Notifications', onTap: () => _push(const NotificationsScreen())),
          ]),
          if (isAdmin) ...[
            const SectionHeader('Administration'),
            FormCard(children: [
              ValueRow(title: 'Guard Management', value: _guards == null ? '' : '$_guards ${_guards == 1 ? 'guard' : 'guards'}', onTap: () => _push(const GuardsScreen())),
              ValueRow(title: 'Authorized People', value: _people == null ? '' : '$_people', onTap: () => _push(const PeopleScreen())),
              ValueRow(title: 'Storage and Retention', onTap: () => _push(const StorageScreen())),
            ]),
          ],
          const SectionHeader('Appearance'),
          const _AppearancePicker(),
          const FootnoteText("System follows your phone's light or dark setting."),
          const SectionHeader('Account'),
          FormCard(children: [
            TwoLineRow(title: user.name, subtitle: user.email, trailing: Text(isAdmin ? 'Security administrator' : 'Guard', style: TextStyle(color: context.colors.secondaryText))),
            const ValueRow(title: 'Change Password', value: 'Not available yet', chevron: false),
            InkWell(
              onTap: _signOut,
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), child: Text('Sign Out', style: TextStyle(fontSize: 16, color: context.accent))),
            ),
          ]),
        ]),
      ),
    );
  }
}

// System / Light / Dark. Applied at once and remembered.
class _AppearancePicker extends StatefulWidget {
  const _AppearancePicker();

  @override
  State<_AppearancePicker> createState() => _AppearancePickerState();
}

class _AppearancePickerState extends State<_AppearancePicker> {
  String _value = 'system';

  @override
  void initState() {
    super.initState();
    LocalSettings.appearance().then((v) {
      if (mounted) setState(() => _value = v);
    });
  }

  @override
  Widget build(BuildContext context) => SegmentedButton<String>(
        key: const Key('appearance'),
        showSelectedIcon: false,
        segments: const [ButtonSegment(value: 'system', label: Text('System')), ButtonSegment(value: 'light', label: Text('Light')), ButtonSegment(value: 'dark', label: Text('Dark'))],
        selected: {_value},
        onSelectionChanged: (s) async {
          setState(() => _value = s.first);
          await AeroSentryApp.setAppearance(s.first);
        },
      );
}
