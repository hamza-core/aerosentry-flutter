import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/alarm_sound.dart';
import '../../domain/alert_watcher.dart';
import '../../domain/incident.dart';
import 'incidents_screen.dart';

// PRESENTATION - how new alerts get your attention while the app is open: pop-ups on top of every screen, the siren
// and vibration. EVERY waiting alert has its own pop-up. Opening or closing one silences the siren and keeps the others;
// a newer alert starts it again. It does nothing when the app is closed or in the background (that would need Google's push service on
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
  List<Incident> waiting = []; // one pop-up each, newest first
  Incident? get shown => waiting.isEmpty ? null : waiting.first; // the newest one
  int get more => waiting.isEmpty ? 0 : waiting.length - 1;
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
    waiting = [for (final id in _ringing) byId[id]!];
    if (waiting.isEmpty) {
      sound.stop();
    } else if (fresh.isNotEmpty) {
      sound.start();
    }
    notifyListeners();
  }

  // Removes ONE pop-up and silences the siren. The others stay. The alert itself is not changed.
  void dismiss(String id) {
    if (!_ringing.contains(id)) return;
    _ringing.remove(id);
    waiting = waiting.where((i) => i.id != id).toList();
    sound.stop();
    notifyListeners();
  }

  void dismissAll() {
    if (_ringing.isEmpty) return;
    _ringing = [];
    waiting = [];
    sound.stop();
    notifyListeners();
  }

  // A pop-up was tapped: leave whatever screen is on top and show that incident.
  void open(Incident incident) {
    dismiss(incident.id);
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
                    builder: (context, _) => alarm.waiting.isEmpty ? const SizedBox.shrink() : AlertBannerList(alarm: alarm),
                  ),
          ),
        ),
      ]);
}

// All the waiting pop-ups, one under the other. A long list scrolls and leaves the rest of the screen usable.
class AlertBannerList extends StatelessWidget {
  const AlertBannerList({super.key, required this.alarm});
  final IncidentAlarm alarm;

  @override
  Widget build(BuildContext context) {
    final count = alarm.waiting.length;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Semantics(
          liveRegion: true,
          child: Column(
            key: const Key('alarm-banner'),
            mainAxisSize: MainAxisSize.min,
            children: [
              if (count > 1)
                Material(
                  color: const Color(0xFF7F1D1D),
                  borderRadius: BorderRadius.circular(12),
                  elevation: 8,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 14, right: 4),
                    child: Row(children: [
                      Expanded(child: Text('$count intruder alerts', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold))),
                      TextButton(key: const Key('alarm-close-all'), onPressed: alarm.dismissAll, child: const Text('Close all', style: TextStyle(color: Colors.white))),
                    ]),
                  ),
                ),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.55),
                child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final incident in alarm.waiting)
                      Padding(
                        key: ValueKey('alarm-card-${incident.id}'),
                        padding: const EdgeInsets.only(top: 8),
                        child: AlertBanner(alarm: alarm, incident: incident),
                      ),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// One pop-up.
class AlertBanner extends StatelessWidget {
  const AlertBanner({super.key, required this.alarm, required this.incident});
  final IncidentAlarm alarm;
  final Incident incident;

  @override
  Widget build(BuildContext context) {
    final i = incident;
    const white = TextStyle(color: Colors.white);
    final time = TimeOfDay.fromDateTime(i.startedAt.toLocal()).format(context);
    return Material(
      color: context.colors.danger,
      borderRadius: BorderRadius.circular(14),
      elevation: 8,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: InkWell(
            key: const Key('alarm-open'),
            onTap: () => alarm.open(i),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Intruder alert', style: white.copyWith(fontSize: 17, fontWeight: FontWeight.bold)),
                    Text('${i.wallName} · cell ${i.cellLabel} · ${i.confidence}%', style: white.copyWith(fontSize: 14)),
                    Text('${i.id} · ${i.cameraName} · $time · Tap to open', style: white.copyWith(fontSize: 12.5)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
        // no tooltip: the pop-up lives above the navigator, where a tooltip has nowhere to be drawn
        Semantics(
          label: 'Close the pop-up of ${i.id}',
          button: true,
          child: IconButton(key: const Key('alarm-dismiss'), onPressed: () => alarm.dismiss(i.id), icon: const Icon(Icons.close, color: Colors.white)),
        ),
      ]),
    );
  }
}
