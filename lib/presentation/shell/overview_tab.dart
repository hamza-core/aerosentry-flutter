import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../../domain/incident.dart';
import '../../domain/perimeter.dart';
import '../../domain/setup.dart';
import '../cameras/add_camera_screen.dart';
import '../cameras/camera_tile.dart';
import '../perimeter/grid_screens.dart';
import '../perimeter/laser_live_screen.dart';
import '../perimeter/wall_screens.dart';
import '../session.dart';
import '../settings/response_screen.dart';
import '../settings/settings_screen.dart';

// The Overview tab, laid out like the iOS app: while the setup is unfinished it leads with the checklist and the next
// step; once everything is on it leads with the live cameras and the protected walls.
class OverviewTab extends StatelessWidget {
  const OverviewTab({
    super.key,
    required this.status,
    required this.loaded,
    required this.error,
    required this.cameras,
    required this.walls,
    required this.grids,
    required this.incidents,
    required this.onReload,
    required this.goToTab,
  });
  final SetupStatus status;
  final bool loaded;
  final String? error;
  final List<Camera> cameras;
  final List<Wall> walls;
  final List<LaserGrid> grids;
  final List<Incident> incidents;
  final Future<void> Function() onReload;
  final void Function(int tab) goToTab; // 1 = Incidents, 2 = Cameras, 3 = Perimeter, 4 = Drones

  Future<void> _push(BuildContext context, Widget screen) async {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => screen));
    await onReload();
  }

  // Opens the screens for a setup step.
  Future<void> _open(BuildContext context, SetupStep step) async {
    switch (step) {
      case SetupStep.camera:
        await openAddCamera(context, onReload);
      case SetupStep.wallCalibration:
        await _push(context, walls.isEmpty ? CreateWallScreen(cameras: cameras, existing: walls) : const WallsListScreen());
      case SetupStep.laserGrid:
        await _push(context, AddGridScreen(suggestedName: 'Laser Grid ${grids.length + 1}'));
      case SetupStep.mapping:
        await _push(context, walls.length == 1 ? MappingScreen(wallId: walls.first.id) : const WallsListScreen());
      case SetupStep.drone:
        goToTab(4);
      case SetupStep.automaticResponse:
        await _push(context, const AutomaticResponseScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    final property = Session.property!;
    final isAdmin = Session.user!.isAdmin;
    final active = incidents.where((i) => i.isActive).firstOrNull;
    final subtitle = active != null
        ? '${property.name} · ${active.stage.title}'
        : (!loaded ? property.name : '${property.name} · ${status.isComplete ? 'System armed · monitoring' : (isAdmin ? 'Setup required' : 'Not monitoring')}');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Overview'),
        actions: [
          TextButton(key: const Key('open-settings'), onPressed: () => _push(context, const SettingsScreen()), child: const Text('Settings')),
        ],
      ),
      body: ScreenBody(onRefresh: onReload, children: [
        PropertyHeader(subtitle: subtitle),
        if (active != null) ..._activeIncident(context, active),
        ErrorText(error),
        if (!loaded)
          const Center(child: Padding(padding: EdgeInsets.all(30), child: CircularProgressIndicator()))
        else if (status.isComplete) ...[
          ..._liveCameras(context),
          ..._laserGrid(context),
          ..._protectedWalls(context, isAdmin),
          if (isAdmin) ..._checklist(context),
          ..._systemConfiguration(context),
        ] else ...[
          if (isAdmin)
            ..._checklist(context)
          else
            const NoticeCard(
                title: 'System not configured',
                message: 'This property is not fully set up, so Aerosentry cannot monitor it yet. A security administrator needs to finish the camera, wall, laser grid, mapping and automatic-response setup.'),
          ..._liveCameras(context),
          ..._laserGrid(context),
        ],
      ]),
    );
  }

  List<Widget> _activeIncident(BuildContext context, Incident i) => [
        SectionHeader(i.stage.title),
        InkWell(
          key: const Key('active-banner'),
          onTap: () => goToTab(1),
          child: FormCard(children: [
            ValueRow(title: 'Location', value: i.locationText, chevron: false),
            ValueRow(title: 'Confidence', value: '${i.confidence}%', onTap: () => goToTab(1)),
          ]),
        ),
      ];

  List<Widget> _checklist(BuildContext context) {
    final next = SetupStep.required.where((s) => !status.isDone(s)).firstOrNull;
    return [
      SectionHeader(status.isComplete ? 'Setup · ready' : 'Setup required'),
      FormCard(children: [
        for (final step in SetupStep.values)
          ValueRow(
            key: Key('step-${step.name}'),
            title: step.title,
            value: status.valueText(step),
            valueColor: step.isOptional ? context.colors.secondaryText : (status.isDone(step) ? context.colors.success : context.colors.warning),
            onTap: () => _open(context, step),
          ),
      ]),
      if (status.isComplete)
        const FootnoteText('Tap any step to review or change it.')
      else ...[
        const FootnoteText('The system cannot monitor anything until these dependencies are complete.'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: status.doneCount / status.totalCount, minHeight: 4)),
        ),
        FootnoteText('${status.doneCount} of ${status.totalCount} steps complete'),
      ],
      if (next != null) PrimaryButton(title: next == SetupStep.camera ? 'Add Camera' : 'Continue: ${next.title}', onPressed: () => _open(context, next)),
    ];
  }

  // The first camera is shown large; the others are smaller tiles, two per row.
  List<Widget> _liveCameras(BuildContext context) {
    if (cameras.isEmpty) return const [];
    final others = cameras.skip(1).take(4).toList();
    return [
      SectionHeader('Live cameras · ${cameras.length}'),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
        child: Column(children: [
          CameraTile(camera: cameras.first, aspect: 3 / 2),
          for (var i = 0; i < others.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                Expanded(child: CameraTile(camera: others[i], compact: true)),
                const SizedBox(width: 10),
                Expanded(child: i + 1 < others.length ? CameraTile(camera: others[i + 1], compact: true) : const SizedBox.shrink()),
              ]),
            ),
        ]),
      ),
      if (cameras.length > 5) FootnoteText('${cameras.length - 5} more cameras are in the Cameras tab.'),
    ];
  }

  // The live laser grid: which beams are cut now, where someone is and where the drone flies.
  List<Widget> _laserGrid(BuildContext context) {
    if (grids.isEmpty) return const [];
    return [
      const SectionHeader('Laser grid'),
      FormCard(children: [
        ValueRow(
          key: const Key('open-laser-live'),
          title: 'Laser grid · live',
          value: grids.length == 1 ? grids.first.name : '${grids.length} grids',
          icon: Icons.grid_on,
          onTap: () => _push(context, LaserLiveScreen(grids: grids)),
        ),
      ]),
    ];
  }

  List<Widget> _protectedWalls(BuildContext context, bool isAdmin) => [
        const SectionHeader('Protected walls'),
        FormCard(children: [
          for (final w in walls)
            TwoLineRow(
              title: w.name,
              subtitle: '${w.cells.length} cells · ${meters(w.totalLength)} m · ${grids.where((g) => g.id == w.laserGridId).firstOrNull?.name ?? 'No grid'}',
              trailing: StatusDot(text: w.statusText, color: w.isMapped ? context.colors.success : context.colors.warning),
              onTap: isAdmin ? () => _push(context, WallDetailScreen(wallId: w.id)) : null,
            ),
        ]),
        if (isAdmin) const FootnoteText('Tap a wall to view or edit its camera, calibration, laser grid and cell links.'),
      ];

  List<Widget> _systemConfiguration(BuildContext context) {
    Widget row(String title, String value) => ValueRow(title: title, value: value, valueColor: context.colors.success, showDot: true, chevron: false);
    final open = incidents.where((i) => i.isActive).length;
    return [
      const SectionHeader('System configuration · System armed'),
      FormCard(children: [
        row('Cameras', '${cameras.length} configured'),
        row('Wall marking', 'Done'),
        row('Laser grid mapping', 'Done'),
        const ValueRow(title: 'Drone', value: 'Not connected', chevron: false),
        row('Automatic response', 'Enabled'),
        ValueRow(title: 'Active incidents', value: '$open', valueColor: open == 0 ? null : context.colors.danger, chevron: false),
      ]),
    ];
  }
}
