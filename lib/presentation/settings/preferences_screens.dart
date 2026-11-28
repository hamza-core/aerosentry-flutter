import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/local_settings.dart';
import '../drones/drones_screen.dart';
import '../session.dart';

// Which events notify this user. DEMO: kept on this phone (the server has no settings functions yet), and push
// notifications to the phone are not built, so these choices do not send anything yet.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  Map<String, bool> _prefs = {};

  @override
  void initState() {
    super.initState();
    LocalSettings.notifications(Session.user!.id).then((p) {
      if (mounted) setState(() => _prefs = p);
    });
  }

  Widget _row(String key, String title, String subtitle) => SwitchListTile(
        key: Key('notif-$key'),
        title: Text(title),
        subtitle: Text(subtitle),
        value: _prefs[key] ?? false,
        onChanged: (v) async {
          setState(() => _prefs = {..._prefs, key: v});
          await LocalSettings.setNotification(Session.user!.id, key, v);
        },
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Notifications')),
        body: SafeArea(
          child: ScreenBody(children: [
            const DemoNotice('Your choices are saved on this phone. Alerts always appear in the Incidents tab while the app is open; notifications outside the app are not built yet.'),
            FormCard(children: [
              _row('intruderDetected', 'Intruder detected', 'A person was found at a watched wall'),
              _row('missionFailures', 'Mission failures', 'A drone mission could not finish'),
              _row('cameraOffline', 'Camera offline', 'A camera stopped sending pictures'),
            ]),
          ]),
        ),
      );
}

// How long recordings are kept. DEMO: the used / total figures are not a real disk reading.
class StorageScreen extends StatefulWidget {
  const StorageScreen({super.key});

  @override
  State<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends State<StorageScreen> {
  int _days = 30;

  @override
  void initState() {
    super.initState();
    LocalSettings.retentionDays(Session.property!.id).then((d) {
      if (mounted) setState(() => _days = d);
    });
  }

  @override
  Widget build(BuildContext context) {
    const used = LocalSettings.usedGB, total = LocalSettings.totalGB;
    return Scaffold(
      appBar: AppBar(title: const Text('Storage and Retention')),
      body: SafeArea(
        child: ScreenBody(children: [
          const DemoNotice('The storage figures are demo values and the retention choice is saved on this phone only: the server does not record or delete footage yet.'),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$used GB of $total GB used', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: used / total, minHeight: 8)),
            ]),
          ),
          FormCard(children: [
            ListTile(
              title: const Text('Keep recordings for'),
              trailing: DropdownButton<int>(
                key: const Key('retention'),
                value: _days,
                underline: const SizedBox.shrink(),
                items: [for (final d in LocalSettings.retentionChoices) DropdownMenuItem(value: d, child: Text('$d days'))],
                onChanged: (d) async {
                  setState(() => _days = d!);
                  await LocalSettings.setRetentionDays(Session.property!.id, d!);
                },
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
