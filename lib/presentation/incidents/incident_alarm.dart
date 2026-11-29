import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/alarm_sound.dart';
import '../../domain/alert_watcher.dart';
import '../../domain/incident.dart';
import 'incidents_screen.dart';

// PRESENTATION - how a new alert gets your attention while the app is open: a pop-up on top of every screen, the siren
// and vibration. It does nothing when the app is closed or in the background (that would need Google's push service on
// the internet, and this system works without internet).

// The alarm of one signed-in main screen: it is told every new incident list.
class IncidentAlarm extends ChangeNotifier {
  IncidentAlarm({AlarmSound? sound}) : sound = sound ?? SirenSound();
  final AlarmSound sound;

  // The alarm of the main screen that is open now (null when signed out). The pop-up listens to this.
  static final ValueNotifier<IncidentAlarm?> current = ValueNotifier(null);
  // The pop-up was tapped: the main screen switches to the Incidents tab.
  static final ValueNotifier<int> openRequests = ValueNotifier(0);
  static final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();

  final AlertWatcher _watcher = AlertWatcher();
  List<String> _ringing = []; // new alerts nobody has looked at yet, newest first
  Incident? shown;
  int get more => _ringing.length - 1;
  bool _closed = false;

  void update(List<Incident> incidents) {
    if (_closed) return;
    final fresh = [for (final i in _watcher.newActive(incidents)) i.id];
    final byId = {for (final i in incidents) i.id: i};
    final before = _ringing.join();
    // An alert somebody has acknowledged or closed (here or on another device) stops ringing.
    _ringing = [...fresh, ..._ringing].where((id) {
      final i = byId[id];
      return i != null && i.isActive && i.acknowledgedBy == null;
    }).toList();
    if (_ringing.join() == before) return;
    shown = _ringing.isEmpty ? null : byId[_ringing.first];
    if (shown == null) {
      sound.stop();
    } else if (fresh.isNotEmpty) {
      sound.start();
    }
    notifyListeners();
  }

  void dismiss() {
    if (_ringing.isEmpty && shown == null) return;
    _ringing = [];
    shown = null;
    sound.stop();
    notifyListeners();
  }

  // The pop-up was tapped: leave whatever screen is on top and show that incident.
  void open() {
    final incident = shown;
    if (incident == null) return;
    dismiss();
    final nav = navigator.currentState;
    if (nav == null) return;
    nav.popUntil((r) => r.isFirst);
    openRequests.value++;
    nav.push<void>(MaterialPageRoute(builder: (_) => IncidentDetailScreen(incident: incident)));
  }

  // Signed out, or another property: the main screen is gone, so is the alarm.
  void close() {
    _closed = true;
    sound.stop();
  }
}

// Wraps the whole app (MaterialApp.builder), so the pop-up lies above every screen and dialog.
class AlarmOverlay extends StatelessWidget {
  const AlarmOverlay({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(children: [
        child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ValueListenableBuilder<IncidentAlarm?>(
            valueListenable: IncidentAlarm.current,
            builder: (context, alarm, _) => alarm == null
                ? const SizedBox.shrink()
                : ListenableBuilder(
                    listenable: alarm,
                    builder: (context, _) => alarm.shown == null ? const SizedBox.shrink() : AlertBanner(alarm: alarm),
                  ),
          ),
        ),
      ]);
}

class AlertBanner extends StatelessWidget {
  const AlertBanner({super.key, required this.alarm});
  final IncidentAlarm alarm;

  @override
  Widget build(BuildContext context) {
    final i = alarm.shown!;
    const white = TextStyle(color: Colors.white);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Semantics(
          liveRegion: true,
          child: Material(
            key: const Key('alarm-banner'),
            color: context.colors.danger,
            borderRadius: BorderRadius.circular(14),
            elevation: 8,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: InkWell(
                  key: const Key('alarm-open'),
                  onTap: alarm.open,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 30),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Intruder alert', style: white.copyWith(fontSize: 17, fontWeight: FontWeight.bold)),
                          Text('${i.wallName} · cell ${i.cellLabel} · ${i.confidence}%', style: white.copyWith(fontSize: 14)),
                          Text('${i.id}${alarm.more > 0 ? ' and ${alarm.more} more' : ''} · Tap to open', style: white.copyWith(fontSize: 12.5)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
              // no tooltip: the pop-up lives above the navigator, where a tooltip has nowhere to be drawn
              Semantics(
                label: 'Dismiss and silence',
                button: true,
                child: IconButton(key: const Key('alarm-dismiss'), onPressed: alarm.dismiss, icon: const Icon(Icons.close, color: Colors.white)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
