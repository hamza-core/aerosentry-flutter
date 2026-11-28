import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/alert_live.dart';
import '../../domain/camera.dart';
import '../../domain/drone.dart';
import '../../domain/incident.dart';
import '../../domain/perimeter.dart';
import '../../domain/setup.dart';
import '../cameras/camera_tile.dart';
import '../cameras/cameras_screen.dart';
import '../drones/drones_screen.dart';
import '../incidents/incidents_screen.dart';
import '../perimeter/perimeter_screen.dart';
import '../session.dart';
import '../settings/response_screen.dart';
import '../settings/settings_screen.dart';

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

  @override
  void initState() {
    super.initState();
    _reload();
    // The server PUSHES alerts (see AlertLive): reload the incidents when one arrives.
    _live = AlertLive.instance.changes.listen((_) => _loadIncidents());
    _safety = Timer.periodic(const Duration(seconds: 60), (_) => _loadIncidents());
  }

  @override
  void dispose() {
    _live?.cancel();
    _safety?.cancel();
    super.dispose();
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
      if (mounted) setState(() => _incidents = list);
    } catch (_) {} // keep what we have; the next push or the 60 s safety net tries again
  }

  SetupStatus get _status => SetupStatus.of(cameras: _cameras, walls: _walls, grids: _grids, droneCount: _drones.length);
  Incident? get _active => _incidents.where((i) => i.isActive).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final isAdmin = Session.user!.isAdmin;
    final tabs = <_Tab>[
      _Tab('Overview', Icons.grid_view_outlined, Icons.grid_view, _OverviewTab(
        status: _status, active: _active, error: _error, onReload: _reload, cameras: _cameras,
        goTo: (i) => setState(() => _index = i), isAdmin: isAdmin, onOpenIncident: () => setState(() => _index = 1),
      )),
      _Tab('Incidents', Icons.warning_amber_outlined, Icons.warning_amber, IncidentsScreen(incidents: _incidents, loaded: _loaded, onReload: _loadIncidents), badge: _active != null),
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
              icon: Badge(isLabelVisible: t.badge, child: Icon(t.icon)),
              selectedIcon: Badge(isLabelVisible: t.badge, child: Icon(t.selectedIcon)),
              label: t.label,
            ),
        ],
      ),
    );
  }
}

class _Tab {
  const _Tab(this.label, this.icon, this.selectedIcon, this.body, {this.badge = false});
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget body;
  final bool badge;
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({
    required this.status,
    required this.active,
    required this.error,
    required this.onReload,
    required this.cameras,
    required this.goTo,
    required this.isAdmin,
    required this.onOpenIncident,
  });
  final SetupStatus status;
  final Incident? active;
  final String? error;
  final Future<void> Function() onReload;
  final List<Camera> cameras;
  final void Function(int tab) goTo;
  final bool isAdmin;
  final VoidCallback onOpenIncident;

  @override
  Widget build(BuildContext context) {
    final property = Session.property!;
    final colors = context.colors;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Overview'),
        actions: [
          IconButton(
            key: const Key('open-settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () async {
              await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
              await onReload();
            },
          ),
        ],
      ),
      body: ScreenBody(onRefresh: onReload, children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
          child: Row(children: [
            Icon(Icons.home_work_outlined, color: context.accent, size: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(property.name, key: const Key('property-name'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                if (property.address.isNotEmpty) Text(property.address, style: TextStyle(color: colors.secondaryText)),
                Text('${Session.user!.name} · ${Session.user!.role.title}', style: TextStyle(fontSize: 13, color: colors.secondaryText)),
              ]),
            ),
          ]),
        ),
        if (active != null)
          InkWell(
            key: const Key('active-banner'),
            onTap: onOpenIncident,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: colors.danger.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppTheme.radius), border: Border.all(color: colors.danger)),
              child: Row(children: [
                Icon(Icons.warning_amber_rounded, color: colors.danger),
                const SizedBox(width: 10),
                Expanded(child: Text('${active!.title} · ${active!.locationText}', style: TextStyle(color: colors.danger, fontWeight: FontWeight.w600))),
                Icon(Icons.chevron_right, color: colors.danger),
              ]),
            ),
          ),
        ErrorText(error),
        const SectionHeader('Cameras'),
        if (cameras.isEmpty)
          const EmptyCard(title: 'No cameras yet', message: 'Add a camera in the Cameras tab and its live picture appears here.')
        else ...[
          CameraTile(camera: cameras.first, aspect: 3 / 2),
          for (var i = 1; i < cameras.length && i < 5; i += 2)
            Row(children: [
              Expanded(child: CameraTile(camera: cameras[i], compact: true)),
              const SizedBox(width: 12),
              Expanded(child: i + 1 < cameras.length && i + 1 < 5 ? CameraTile(camera: cameras[i + 1], compact: true) : const SizedBox.shrink()),
            ]),
          if (cameras.length > 5) FootnoteText('${cameras.length - 5} more cameras are in the Cameras tab.'),
        ],
        SectionHeader('Setup · ${status.doneCount} of ${SetupStep.values.length} done'),
        ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: status.doneCount / SetupStep.values.length, minHeight: 6)),
        FormCard(children: [
          for (final step in SetupStep.values)
            ValueRow(
              key: Key('step-${step.name}'),
              title: step.title,
              value: status.valueText(step),
              valueColor: status.isDone(step) ? colors.success : colors.warning,
              showDot: true,
              onTap: !isAdmin && step != SetupStep.camera
                  ? null
                  : () async {
                      switch (step) {
                        case SetupStep.camera:
                          goTo(2);
                        case SetupStep.drone:
                          goTo(4);
                        case SetupStep.automaticResponse:
                          await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => ResponseScreen(status: status)));
                          await onReload();
                        default:
                          goTo(3);
                      }
                    },
            ),
        ]),
        const FootnoteText('The drone step uses demo drones kept on this phone: the server has no drone feature yet, and it is not needed to start watching.'),
      ]),
    );
  }
}
