import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../../domain/perimeter.dart';
import '../session.dart';
import 'annotate_wall_screen.dart';
import 'cells_screen.dart';
import 'grid_screens.dart';
import 'wall_picture.dart';
import '../cameras/live_video.dart';

// Step 1 of a new wall: a name and the camera that sees it.
class CreateWallScreen extends StatefulWidget {
  const CreateWallScreen({super.key, required this.cameras, required this.existing});
  final List<Camera> cameras;
  final List<Wall> existing;

  @override
  State<CreateWallScreen> createState() => _CreateWallScreenState();
}

class _CreateWallScreenState extends State<CreateWallScreen> {
  late final _name = TextEditingController(text: 'Wall ${widget.existing.length + 1}');
  String? _cameraId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cameraId = widget.cameras.firstOrNull?.id;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _error = 'Enter a wall name.');
    if (_cameraId == null) return setState(() => _error = 'Choose a camera for this wall.');
    if (widget.existing.any((w) => w.name.toLowerCase() == name.toLowerCase())) {
      return setState(() => _error = 'A wall with this name already exists. Choose a different name.');
    }
    setState(() => _error = null);
    final camera = widget.cameras.firstWhere((c) => c.id == _cameraId);
    final created = await Navigator.push<Wall>(context, MaterialPageRoute(builder: (_) => AnnotateWallScreen(camera: camera, name: name)));
    if (created == null || !mounted) return;
    // The wall exists now: open the cell editor, then come back to the Perimeter tab.
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => CellsScreen(wallId: created.id)));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Create Wall')),
        body: SafeArea(
          child: ScreenBody(children: [
            if (widget.cameras.where((c) => c.id == _cameraId).firstOrNull case final chosen?)
              ClipRRect(
                borderRadius: BorderRadius.circular(AppTheme.radius),
                child: SizedBox(height: 220, child: LiveVideo(key: ValueKey(chosen.id), camera: chosen)),
              ),
            const SectionHeader('Covering camera'),
            if (widget.cameras.isEmpty)
              const EmptyCard(title: 'No cameras configured', message: 'Add a camera first. The wall is marked on its picture.')
            else
              FormCard(children: [
                for (final c in widget.cameras)
                  ListTile(
                    key: Key('camera-${c.name}'),
                    title: Text(c.name),
                    subtitle: Text(c.source.title),
                    trailing: _cameraId == c.id ? Icon(Icons.check, color: context.accent) : null,
                    onTap: () => setState(() => _cameraId = c.id),
                  ),
              ]),
            const FootnoteText("A camera can cover several walls. Next you mark this wall on a picture from the camera (its top and bottom edge), then its cells. The wall is tied to this camera and its picture size, so the camera cannot be changed later. Pictures come from phone cameras for now."),
            const SectionHeader('Wall'),
            FormCard(children: [LabeledFieldRow(label: 'Name', controller: _name, hint: 'Wall 1', fieldKey: const Key('wall-name'))]),
            ErrorText(_error),
            PrimaryButton(title: 'Next: Annotate Wall', onPressed: _next),
          ]),
        ),
      );
}

// One wall: its configuration and cells. Loads the wall again every time it is shown, so it is always current.
class WallDetailScreen extends StatefulWidget {
  const WallDetailScreen({super.key, required this.wallId});
  final String wallId;

  @override
  State<WallDetailScreen> createState() => _WallDetailScreenState();
}

class _WallDetailScreenState extends State<WallDetailScreen> {
  Wall? _wall;
  List<LaserGrid> _grids = [];
  List<Camera> _cameras = [];
  String? _error;
  WallCheck? _check; // the server's answer to "is this wall ready?"

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _checkWall() async {
    setState(() { _check = null; _error = null; });
    try {
      final result = await Session.container.perimeter.check(_wall!, Session.property!);
      if (mounted) setState(() => _check = result);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _load() async {
    try {
      final property = Session.property!;
      final walls = await Session.container.perimeter.walls(property);
      final grids = await Session.container.perimeter.grids(property);
      final cameras = await Session.container.cameras.cameras(property);
      final wall = walls.where((w) => w.id == widget.wallId).firstOrNull;
      if (!mounted) return;
      if (wall == null) return Navigator.pop(context); // it was deleted
      setState(() { _wall = wall; _grids = grids; _cameras = cameras; _error = null; _check = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _push(Widget screen) async {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => screen));
    await _load();
  }

  Future<void> _rename() async {
    final controller = TextEditingController(text: _wall!.name);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Rename Wall'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Save')),
        ],
      ),
    );
    if (name == null) return;
    try {
      await Session.container.perimeter.rename(_wall!, name, Session.property!);
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _delete() async {
    final ok = await confirm(context, title: 'Delete ${_wall!.name}?', message: 'The wall, its cells and its laser links will be removed.', action: 'Delete', destructive: true);
    if (!ok) return;
    try {
      await Session.container.perimeter.deleteWall(_wall!, Session.property!);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final wall = _wall;
    if (wall == null) {
      return Scaffold(appBar: AppBar(title: const Text('Wall')), body: Center(child: _error == null ? const CircularProgressIndicator() : ErrorText(_error)));
    }
    final camera = _cameras.where((c) => c.id == wall.cameraId).firstOrNull;
    final grid = _grids.where((g) => g.id == wall.laserGridId).firstOrNull;
    final warn = context.colors.warning;
    final ok = context.colors.success;
    return Scaffold(
      appBar: AppBar(title: Text(wall.name)),
      body: SafeArea(
        child: ScreenBody(onRefresh: _load, children: [
          WallPicture(wall: wall, camera: camera, chip: camera?.name),
          const SectionHeader('Configuration'),
          FormCard(children: [
            ValueRow(title: 'Wall cells', value: '${wall.cells.length} cells · ${meters(wall.totalLength)} m', onTap: () => _push(CellsScreen(wallId: wall.id))),
            ValueRow(title: 'Camera', value: camera?.name ?? 'Not assigned', chevron: false),
            ValueRow(
              title: 'Wall annotation',
              value: wall.isAnnotated ? 'Marked' : 'Not marked',
              valueColor: wall.isAnnotated ? ok : warn,
              showDot: true,
              onTap: camera == null ? null : () => _push(AnnotateWallScreen(camera: camera, wall: wall)),
            ),
            ValueRow(title: 'Cell marking', value: wall.isMarked ? 'Marked' : 'Not marked', valueColor: wall.isMarked ? ok : warn, showDot: true, onTap: () => _push(CellsScreen(wallId: wall.id))),
            ValueRow(title: 'Laser grid', value: grid?.name ?? 'None', valueColor: grid == null ? warn : null, onTap: () => _push(MappingScreen(wallId: wall.id))),
            ValueRow(title: 'Cell links', value: wall.laserGridId == null ? 'No grid' : (wall.isMapped ? 'Linked' : (wall.areCellsLinked ? 'No camera position' : 'Unlinked')), valueColor: wall.isMapped ? ok : warn, showDot: true, onTap: () => _push(MappingScreen(wallId: wall.id))),
          ]),
          const FootnoteText('Every item can be changed at any time. Changes that affect cells or links ask for confirmation first.'),
          if (wall.cells.isNotEmpty) ...[
            const SectionHeader('Cells'),
            FormCard(children: [
              for (final c in wall.cells)
                TwoLineRow(
                  title: '${c.label} · ${wall.rangeText(c)}',
                  subtitle: c.isLinked ? 'Linked · ${c.route.length} squares' : 'Not linked',
                  trailing: Text('${meters(c.lengthMeters)} m', style: TextStyle(color: context.colors.secondaryText)),
                ),
            ]),
          ],
          ErrorText(_error),
          if (_check != null)
            FormCard(children: [
              TwoLineRow(
                title: _check!.isReady ? 'This wall is ready' : 'Not ready yet',
                subtitle: _check!.isReady ? 'Checked by the server.' : _check!.problems.map((p) => '• $p').join('\n'),
              ),
            ]),
          SecondaryButton(title: 'Check if Ready', onPressed: _checkWall),
          SecondaryButton(title: 'Edit Wall', onPressed: _rename),
          DangerButton(title: 'Delete Wall', onPressed: _delete),
        ]),
      ),
    );
  }
}

// One wall in a list: picture, name, "Camera · 3 cells" and its status.
class WallRow extends StatelessWidget {
  const WallRow({super.key, required this.wall, required this.cameraName, required this.onTap});
  final Wall wall;
  final String? cameraName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TwoLineRow(
        key: Key('wall-${wall.name}'),
        leading: Container(width: 56, height: 40, decoration: BoxDecoration(color: context.colors.videoBase, borderRadius: BorderRadius.circular(6)), child: const Icon(Icons.videocam, color: Colors.white38)),
        title: wall.name,
        subtitle: '${cameraName ?? 'No camera'} · ${wall.cells.length} cells',
        trailing: StatusDot(text: wall.statusText, color: wall.isMapped ? context.colors.success : context.colors.warning),
        onTap: onTap,
        chevron: true,
      );
}

// The walls list, opened from the Overview checklist.
class WallsListScreen extends StatefulWidget {
  const WallsListScreen({super.key});

  @override
  State<WallsListScreen> createState() => _WallsListScreenState();
}

class _WallsListScreenState extends State<WallsListScreen> {
  List<Wall> _walls = [];
  List<Camera> _cameras = [];
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final walls = await Session.container.perimeter.walls(Session.property!);
      final cameras = await Session.container.cameras.cameras(Session.property!);
      if (mounted) setState(() { _walls = walls; _cameras = cameras; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
    if (mounted) setState(() => _loaded = true);
  }

  Future<void> _push(Widget screen) async {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => screen));
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Walls')),
        body: SafeArea(
          child: ScreenBody(onRefresh: _load, children: [
            const SectionHeader('Walls'),
            ErrorText(_error),
            if (_loaded && _walls.isEmpty) const EmptyCard(title: 'No walls yet', message: 'Create a wall to start protecting a perimeter.'),
            if (_walls.isNotEmpty)
              FormCard(children: [
                for (final w in _walls)
                  WallRow(wall: w, cameraName: _cameras.where((c) => c.id == w.cameraId).firstOrNull?.name, onTap: () => _push(WallDetailScreen(wallId: w.id))),
              ]),
            const FootnoteText('Pick a wall to mark or edit its cells or link it to a laser grid. Or create a new wall.'),
            PrimaryButton(title: 'Create Wall', onPressed: () => _push(CreateWallScreen(cameras: _cameras, existing: _walls))),
          ]),
        ),
      );
}
