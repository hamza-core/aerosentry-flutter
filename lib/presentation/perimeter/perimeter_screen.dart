import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../../domain/perimeter.dart';
import 'grid_screens.dart';
import 'wall_screens.dart';

// The Perimeter tab (admins): walls and laser grids.
class PerimeterScreen extends StatelessWidget {
  const PerimeterScreen({super.key, required this.walls, required this.grids, required this.cameras, required this.loaded, required this.onReload});
  final List<Wall> walls;
  final List<LaserGrid> grids;
  final List<Camera> cameras;
  final bool loaded;
  final Future<void> Function() onReload;

  @override
  Widget build(BuildContext context) {
    String cameraName(String? id) => cameras.where((c) => c.id == id).firstOrNull?.name ?? 'No camera';
    return Scaffold(
      appBar: AppBar(title: const Text('Perimeter')),
      body: ScreenBody(onRefresh: onReload, children: [
        const SectionHeader('Walls'),
        if (loaded && walls.isEmpty) const EmptyCard(title: 'No walls yet', message: 'Create a wall to start protecting a perimeter.'),
        if (walls.isNotEmpty)
          FormCard(children: [
            for (final w in walls)
              InkWell(
                key: Key('wall-${w.name}'),
                onTap: () async {
                  await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => WallDetailScreen(wallId: w.id)));
                  await onReload();
                },
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    Container(width: 52, height: 38, decoration: BoxDecoration(color: context.colors.videoBase, borderRadius: BorderRadius.circular(6)), child: const Icon(Icons.apartment, color: Colors.white38)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(w.name, style: const TextStyle(fontSize: 16)),
                      Text('${cameraName(w.cameraId)} · ${w.cells.length} cells', style: TextStyle(fontSize: 13, color: context.colors.secondaryText)),
                    ])),
                    Container(width: 8, height: 8, margin: const EdgeInsets.only(right: 6), decoration: BoxDecoration(color: w.isMapped ? context.colors.success : context.colors.warning, shape: BoxShape.circle)),
                    Text(w.statusText, style: TextStyle(color: w.isMapped ? context.colors.success : context.colors.warning)),
                    Icon(Icons.chevron_right, color: context.colors.secondaryText),
                  ]),
                ),
              ),
          ]),
        const FootnoteText('Pick a wall to mark or edit its cells, or link it to a laser grid. Or create a new wall.'),
        PrimaryButton(
          title: 'Create Wall',
          onPressed: () async {
            await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => CreateWallScreen(cameras: cameras, existing: walls)));
            await onReload();
          },
        ),
        const SectionHeader('Laser grids'),
        if (loaded && grids.isEmpty) const EmptyCard(title: 'No laser grids yet', message: 'Add the grid of laser squares the drone follows.'),
        if (grids.isNotEmpty)
          FormCard(children: [
            for (final g in grids) ValueRow(title: g.name, value: g.sizeText, chevron: false),
          ]),
        SecondaryButton(
          title: 'Add Laser Grid',
          onPressed: () async {
            await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => AddGridScreen(suggestedName: 'Laser Grid ${grids.length + 1}')));
            await onReload();
          },
        ),
      ]),
    );
  }
}
