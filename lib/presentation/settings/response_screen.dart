import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/setup.dart';
import '../session.dart';

// Automatic response, laid out like the iOS app. With no drone yet, switching it ON makes the system start WATCHING
// every wall: a person climbing a watched wall raises an alert. The worker must be running to send the pictures.
class AutomaticResponseScreen extends StatefulWidget {
  const AutomaticResponseScreen({super.key});

  @override
  State<AutomaticResponseScreen> createState() => _AutomaticResponseScreenState();
}

class _AutomaticResponseScreenState extends State<AutomaticResponseScreen> {
  SetupStatus? _status;
  int _walls = 0;
  int _threshold = ResponseService.defaultThreshold;
  bool _busy = false;
  String? _error;

  String get _key => 'responseThreshold.${Session.property!.id}';
  bool get _on => _status?.automaticResponseOn ?? false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final saved = p.getInt(_key);
      if (saved != null && mounted) setState(() => _threshold = saved);
    });
    _load();
  }

  Future<void> _load() async {
    try {
      final property = Session.property!;
      final c = Session.container;
      final cameras = await c.cameras.cameras(property);
      final walls = await c.perimeter.walls(property);
      final grids = await c.perimeter.grids(property);
      if (mounted) setState(() { _status = SetupStatus.of(cameras: cameras, walls: walls, grids: grids); _walls = walls.length; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _apply(bool on, int threshold) async {
    final status = _status;
    if (status == null) return;
    setState(() { _busy = true; _error = null; });
    try {
      final service = Session.container.response;
      if (on) {
        await service.activate(status, threshold, Session.property!);
      } else {
        await service.deactivate(Session.property!);
      }
      (await SharedPreferences.getInstance()).setInt(_key, threshold);
      if (mounted) setState(() => _threshold = threshold);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _askToActivate() async {
    final ok = await confirm(context,
        title: 'Activate Automatic Response?',
        message: 'Every wall will be watched. A person climbing a watched wall raises an alert. No drone is connected, so none is sent.',
        action: 'Activate');
    if (ok) await _apply(true, _threshold);
  }

  Future<void> _changeThreshold(int value) async {
    if (_on) {
      await _apply(true, value);
    } else {
      setState(() => _threshold = value);
      (await SharedPreferences.getInstance()).setInt(_key, value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = Session.user!.isAdmin;
    final status = _status;
    final missing = status?.missingForResponse ?? const <String>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Automatic Response')),
      body: SafeArea(
        child: ScreenBody(onRefresh: _load, children: [
          const SectionHeader('Policy'),
          FormCard(children: [
            SwitchListTile(
              key: const Key('response-switch'),
              title: const Text('Automatic response'),
              value: _on,
              // Turning it on asks first; the switch moves once it is activated.
              onChanged: !isAdmin || _busy || status == null ? null : (v) => v ? _askToActivate() : _apply(false, _threshold),
            ),
            ListTile(
              title: const Text('Detection threshold'),
              trailing: DropdownButton<int>(
                value: _threshold,
                underline: const SizedBox.shrink(),
                items: [for (final t in ResponseService.thresholds) DropdownMenuItem(value: t, child: Text('$t%'))],
                onChanged: !isAdmin || _busy ? null : (t) => _changeThreshold(t!),
              ),
            ),
            const ValueRow(title: 'Drone', value: 'Not connected', chevron: false),
            ValueRow(title: 'Walls to watch', value: _walls == 1 ? '1 wall' : '$_walls walls', chevron: false),
          ]),
          const FootnoteText('Turning this on watches every wall. The camera worker must be running. No drone is sent yet.'),
          if (status != null && !_on && missing.isNotEmpty)
            Text('Finish these first: ${missing.join(', ')}.', style: TextStyle(fontSize: 13, color: context.colors.warning)),
          ErrorText(_error),
          if (isAdmin && !_on) PrimaryButton(title: 'Activate Automatic Response', loading: _busy, onPressed: status != null && missing.isEmpty ? _askToActivate : null),
        ]),
      ),
    );
  }
}
