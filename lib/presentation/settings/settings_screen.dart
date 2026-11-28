import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../main.dart' show RootGate;
import '../session.dart';
import '../../data/local_settings.dart';
import '../../main.dart' show AeroSentryApp;
import '../people/people_screens.dart';
import 'preferences_screens.dart';
import 'guards_screen.dart';
import 'properties_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = Session.user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ScreenBody(children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
            child: Row(children: [
              CircleAvatar(radius: 26, backgroundColor: context.accent.withValues(alpha: 0.15), child: Text(_initials(user.name), style: TextStyle(color: context.accent, fontWeight: FontWeight.bold))),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(user.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                Text(user.email, style: TextStyle(color: context.colors.secondaryText)),
                Text(user.role.title, style: TextStyle(fontSize: 13, color: context.colors.secondaryText)),
              ])),
            ]),
          ),
          const SectionHeader('Property'),
          FormCard(children: [
            ValueRow(
              title: 'Properties',
              value: Session.property?.name ?? '',
              onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PropertiesScreen())),
            ),
          ]),
          if (user.isAdmin) ...[
            const SectionHeader('Team'),
            FormCard(children: [
              ValueRow(
                title: 'Guard Management',
                onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const GuardsScreen())),
              ),
              ValueRow(
                title: 'Authorized People',
                onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PeopleScreen())),
              ),
            ]),
          ],
          const SectionHeader('Preferences'),
          FormCard(children: [
            ValueRow(title: 'Notifications', onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()))),
            if (user.isAdmin) ValueRow(title: 'Storage and Retention', onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const StorageScreen()))),
            const _AppearanceRow(),
          ]),
          const SectionHeader('Account'),
          FormCard(children: [
            ValueRow(
              title: 'Change Password',
              value: 'Not available yet',
              chevron: false,
            ),
          ]),
          SecondaryButton(
            title: 'Sign Out',
            destructive: true,
            onPressed: () async {
              final ok = await confirm(context, title: 'Sign out?', message: 'You will need to sign in again.', action: 'Sign Out', destructive: true);
              if (!ok || !context.mounted) return;
              Navigator.of(context).popUntil((r) => r.isFirst);
              await Session.signOut();
              RootGate.refresh();
            },
          ),
        ]),
      ),
    );
  }

  String _initials(String name) {
    final letters = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join();
    return letters.toUpperCase();
  }
}

// System / Light / Dark. Applied at once and remembered.
class _AppearanceRow extends StatefulWidget {
  const _AppearanceRow();

  @override
  State<_AppearanceRow> createState() => _AppearanceRowState();
}

class _AppearanceRowState extends State<_AppearanceRow> {
  String _value = 'system';

  @override
  void initState() {
    super.initState();
    LocalSettings.appearance().then((v) {
      if (mounted) setState(() => _value = v);
    });
  }

  @override
  Widget build(BuildContext context) => ListTile(
        title: const Text('Appearance'),
        trailing: DropdownButton<String>(
          key: const Key('appearance'),
          value: _value,
          underline: const SizedBox.shrink(),
          items: const [
            DropdownMenuItem(value: 'system', child: Text('System')),
            DropdownMenuItem(value: 'light', child: Text('Light')),
            DropdownMenuItem(value: 'dark', child: Text('Dark')),
          ],
          onChanged: (v) async {
            setState(() => _value = v!);
            await AeroSentryApp.setAppearance(v!);
          },
        ),
      );
}
