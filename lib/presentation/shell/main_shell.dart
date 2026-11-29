import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/alert_live.dart';
import '../../domain/camera.dart';
import '../../domain/drone.dart';
import '../../domain/incident.dart';
import '../../domain/perimeter.dart';
import '../../domain/setup.dart';
import '../cameras/cameras_screen.dart';
import '../drones/drones_screen.dart';
import '../incidents/incident_alarm.dart';
import '../incidents/incidents_screen.dart';
import '../perimeter/perimeter_screen.dart';
import '../session.dart';
import 'overview_tab.dart';

// The tabs of the main app. Admins see the Perimeter tab; guards do not (same as the iOS app).
// The shell loads what several tabs share (cameras, walls, laser grids, incidents) and hands it down.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  List<Camera> _cameras = [];
  List<Wall> _walls = [];
  List<LaserGrid> _grids = [];
  List<Incident> _incidents = [];
  List<Drone> _drones = [];
  bool _loaded = false;
  String? _error;
  StreamSubscription<void>? _live;
  Timer? _safety;
  final IncidentAlarm _alarm = IncidentAlarm();

  @override
  void initState() {
    super.initState();
    // After this frame: the pop-up may not be rebuilt while the screen is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) IncidentAlarm.current.value = _alarm;
    });
    IncidentAlarm.openRequests.addListener(_showIncidentsTab);
    _reload();
    // The server PUSHES alerts (see AlertLive): reload the incidents when one arrives.
    _live = AlertLive.instance.changes.listen((_) => _loadIncidents());
    _safety = Timer.periodic(const Duration(seconds: 60), (_) => _loadIncidents());
  }

  @override
  void dispose() {
    _live?.cancel();
    _safety?.cancel();
    IncidentAlarm.openRequests.removeListener(_showIncidentsTab);
    _alarm.close();
    final alarm = _alarm;
    // Later: the widget tree is locked while screens are being removed. Another main screen may have taken over.
    Future<void>.microtask(() {
      if (IncidentAlarm.current.value == alarm) IncidentAlarm.current.value = null;
    });
    super.dispose();
  }

  void _showIncidentsTab() {
    if (mounted) setState(() => _index = 1);
  }

  Future<void> _reload() async {
    final property = Session.property!;
    final c = Session.container;
    try {
      final cameras = await c.cameras.cameras(property);
      final walls = await c.perimeter.walls(property);
      final grids = await c.perimeter.grids(property);
      final drones = await c.drones.drones(property);
      if (mounted) setState(() { _cameras = cameras; _walls = walls; _grids = grids; _drones = drones; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
    await _loadIncidents();
    if (mounted) setState(() => _loaded = true);
  }

  Future<void> _loadIncidents() async {
    try {
      final list = await Session.container.incidents.incidents(Session.property!);
      if (mounted) {
        setState(() => _incidents = list);
        _alarm.update(list);
      }
    } catch (_) {} // keep what we have; the next push or the 60 s safety net tries again
  }

  SetupStatus get _status => SetupStatus.of(cameras: _cameras, walls: _walls, grids: _grids, droneCount: _drones.length);

  @override
  Widget build(BuildContext context) {
    final isAdmin = Session.user!.isAdmin;
    final tabs = <_Tab>[
      _Tab('Overview', Icons.grid_view_outlined, Icons.grid_view, OverviewTab(
        status: _status, loaded: _loaded, error: _error, cameras: _cameras, walls: _walls, grids: _grids, incidents: _incidents,
        onReload: _reload, goToTab: (i) => setState(() => _index = i == 4 && !isAdmin ? 3 : i),
      )),
      _Tab('Incidents', Icons.warning_amber_outlined, Icons.warning_amber, IncidentsScreen(incidents: _incidents, loaded: _loaded, onReload: _loadIncidents), badge: _incidents.where((i) => i.isActive).length),
      _Tab('Cameras', Icons.videocam_outlined, Icons.videocam, CamerasScreen(cameras: _cameras, loaded: _loaded, error: _error, onReload: _reload)),
      if (isAdmin) _Tab('Perimeter', Icons.apartment_outlined, Icons.apartment, PerimeterScreen(walls: _walls, grids: _grids, cameras: _cameras, loaded: _loaded, onReload: _reload)),
      _Tab('Drones', Icons.grain_outlined, Icons.grain, DronesScreen(drones: _drones, grids: _grids, loaded: _loaded, onReload: _reload)),
    ];
    if (_index >= tabs.length) _index = 0;

    return Scaffold(
      body: SafeArea(bottom: false, child: IndexedStack(index: _index, children: [for (final t in tabs) t.body])),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final t in tabs)
            NavigationDestination(
              icon: Badge.count(count: t.badge, isLabelVisible: t.badge > 0, child: Icon(t.icon)),
              selectedIcon: Badge.count(count: t.badge, isLabelVisible: t.badge > 0, child: Icon(t.selectedIcon)),
              label: t.label,
            ),
        ],
      ),
    );
  }
}

class _Tab {
  const _Tab(this.label, this.icon, this.selectedIcon, this.body, {this.badge = 0});
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget body;
  final int badge;
}
