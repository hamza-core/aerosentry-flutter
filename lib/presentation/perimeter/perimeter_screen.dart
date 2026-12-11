import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../../domain/perimeter.dart';
import '../settings/response_screen.dart';
import 'grid_screens.dart';
import 'laser_live_screen.dart';
import 'wall_screens.dart';

// The Perimeter tab (admins): walls, laser grids and the automatic response.
class PerimeterScreen extends StatelessWidget {
  const PerimeterScreen({super.key, required this.walls, required this.grids, required this.cameras, required this.loaded, required this.onReload});
  final List<Wall> walls;
  final List<LaserGrid> grids;
  final List<Camera> cameras;
  final bool loaded;
  final Future<void> Function() onReload;

  Future<void> _push(BuildContext context, Widget screen) async {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => screen));
    await onReload();
  }

  void _addWall(BuildContext context) => _push(context, CreateWallScreen(cameras: cameras, existing: walls));
  void _addGrid(BuildContext context) => _push(context, AddGridScreen(suggestedName: 'Laser Grid ${grids.length + 1}'));

  @override
  Widget build(BuildContext context) {
    final watching = walls.isNotEmpty && walls.every((w) => w.detectionEnabled);
    return Scaffold(
      appBar: AppBar(title: const Text('Perimeter'), actions: [
        PopupMenuButton<String>(
          key: const Key('perimeter-add'),
          onSelected: (v) => v == 'wall' ? _addWall(context) : _addGrid(context),
          itemBuilder: (_) => const [PopupMenuItem(value: 'wall', child: Text('Add Wall')), PopupMenuItem(value: 'grid', child: Text('Add Laser Grid'))],
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text('Add', style: TextStyle(color: context.accent, fontSize: 16))),
        ),
      ]),
      body: ScreenBody(onRefresh: onReload, children: [
        const SectionHeader('Walls'),
        if (walls.isEmpty)
          const EmptyCard(title: 'No walls configured', message: 'Add a wall to start protecting a perimeter.')
        else
          FormCard(children: [
            for (final w in walls)
              WallRow(wall: w, cameraName: cameras.where((c) => c.id == w.cameraId).firstOrNull?.name, onTap: () => _push(context, WallDetailScreen(wallId: w.id))),
          ]),
        const FootnoteText('Each wall has its own camera, calibration, laser grid and cell links. Tap a wall to view or edit it.'),
        const SectionHeader('Laser grids'),
        if (grids.isEmpty)
          const EmptyCard(title: 'No laser grids', message: 'Add the laser grid installed on your walls.')
        else
          FormCard(children: [
            for (final g in grids)
              TwoLineRow(
                key: Key('grid-${g.name}'),
                title: g.name,
                subtitle: '${g.sizeText} · ${walls.where((w) => w.laserGridId == g.id).length} walls',
                chevron: true,
                onTap: () => _push(context, AddGridScreen(suggestedName: g.name, editing: g, usedBy: [for (final w in walls) if (w.laserGridId == g.id) w.name])),
              ),
          ]),
        const FootnoteText('A laser grid can serve one or several walls. Tap a grid to edit or delete it.'),
        if (grids.isNotEmpty)
          FormCard(children: [
            ValueRow(key: const Key('perimeter-laser-live'), title: 'Laser grid · live', icon: Icons.grid_on, onTap: () => _push(context, LaserLiveScreen(grids: grids))),
          ]),
        const SectionHeader('Response'),
        FormCard(children: [
          ValueRow(
            title: 'Automatic response',
            value: watching ? 'Activated' : 'Not activated',
            valueColor: watching ? context.colors.success : context.colors.warning,
            showDot: true,
            onTap: () => _push(context, const AutomaticResponseScreen()),
          ),
        ]),
        PrimaryButton(title: 'Add Wall', onPressed: () => _addWall(context)),
        SecondaryButton(title: 'Add Laser Grid', onPressed: () => _addGrid(context)),
      ]),
    );
  }
}
