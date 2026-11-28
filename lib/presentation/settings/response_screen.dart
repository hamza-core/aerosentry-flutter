import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/widgets.dart';
import '../../domain/setup.dart';
import '../session.dart';

// Automatic response. With no drone yet, switching it ON makes the system start WATCHING every wall: the intrusion
// model looks at the camera pictures, and a person at a wall raises an alert. The worker must be running to send
// the pictures. The confidence is how sure the model must be before it raises an alarm.
class ResponseScreen extends StatefulWidget {
  const ResponseScreen({super.key, required this.status});
  final SetupStatus status;

  @override
  State<ResponseScreen> createState() => _ResponseScreenState();
}

class _ResponseScreenState extends State<ResponseScreen> {
  late bool _on = widget.status.automaticResponseOn;
  int _threshold = ResponseService.defaultThreshold;
  bool _busy = false;
  String? _error;

  String get _key => 'responseThreshold.${Session.property!.id}';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final saved = p.getInt(_key);
      if (saved != null && mounted) setState(() => _threshold = saved);
    });
  }

  Future<void> _apply(bool on, int threshold) async {
    setState(() { _busy = true; _error = null; });
    try {
      final service = Session.container.response;
      if (on) {
        await service.activate(widget.status, threshold, Session.property!);
      } else {
        await service.deactivate(Session.property!);
      }
      (await SharedPreferences.getInstance()).setInt(_key, threshold);
      if (mounted) setState(() { _on = on; _threshold = threshold; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Automatic Response')),
        body: SafeArea(
          child: ScreenBody(children: [
            FormCard(children: [
              SwitchListTile(
                key: const Key('response-switch'),
                title: const Text('Automatic response'),
                subtitle: Text(_on ? 'Activated: the walls are being watched' : 'Not activated'),
                value: _on,
                onChanged: _busy ? null : (v) => _apply(v, _threshold),
              ),
              ListTile(
                title: const Text('Detection confidence'),
                trailing: DropdownButton<int>(
                  value: _threshold,
                  underline: const SizedBox.shrink(),
                  items: [for (final t in ResponseService.thresholds) DropdownMenuItem(value: t, child: Text('$t%'))],
                  onChanged: _busy ? null : (t) => _apply(_on, t!),
                ),
              ),
            ]),
            if (_busy) const Center(child: CircularProgressIndicator()),
            ErrorText(_error),
            const FootnoteText('Activating starts watching every wall of this property. It needs the camera, wall calibration, laser grid and mapping to be finished. The drone is not connected yet, so a detection raises an alert for the guards and does not send a drone. The intrusion model service and the ingest worker must be running.'),
          ]),
        ),
      );
}
