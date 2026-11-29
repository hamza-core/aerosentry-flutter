import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../../domain/perimeter.dart';
import '../session.dart';
import 'wall_picture.dart';

// Add or edit a laser grid: columns, rows and the size of one square.
class AddGridScreen extends StatefulWidget {
  const AddGridScreen({super.key, required this.suggestedName, this.assignToWallId, this.editing, this.usedBy = const []});
  final LaserGrid? editing; // when given, this grid is changed (or deleted)
  final List<String> usedBy; // names of the walls that use it
  final String suggestedName;
  final String? assignToWallId; // when given, the new grid is assigned to that wall

  @override
  State<AddGridScreen> createState() => _AddGridScreenState();
}

class _AddGridScreenState extends State<AddGridScreen> {
  late final _name = TextEditingController(text: widget.editing?.name ?? widget.suggestedName);
  late final _columns = TextEditingController(text: '${widget.editing?.columns ?? 10}');
  late final _rows = TextEditingController(text: '${widget.editing?.rows ?? 10}');
  late final _size = TextEditingController(text: widget.editing == null ? '3' : meters(widget.editing!.squareSize));
  Wall? _forWall; // the wall the new grid is for
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.assignToWallId != null) {
      Session.container.perimeter.walls(Session.property!).then((all) {
        if (mounted) setState(() => _forWall = all.where((w) => w.id == widget.assignToWallId).firstOrNull);
      }).catchError((Object _) {});
    }
  }

  int get _cols => int.tryParse(_columns.text.trim()) ?? 0;
  int get _rowCount => int.tryParse(_rows.text.trim()) ?? 0;
  double get _metres => double.tryParse(_size.text.trim().replaceAll(',', '.')) ?? 0;

  String get _coverage {
    final length = _cols * _metres;
    final wall = _forWall;
    if (wall == null) return 'Row 0 spans ${meters(length)} m.';
    return length >= wall.totalLength
        ? 'Row 0 spans ${meters(length)} m and covers the ${meters(wall.totalLength)} m wall.'
        : 'Row 0 spans ${meters(length)} m, which is shorter than the ${meters(wall.totalLength)} m wall.';
  }

  Future<void> _ask() async {
    final ok = await confirm(context,
        title: 'Add ${_name.text}?',
        message: 'A $_cols × $_rowCount grid with ${meters(_metres)} m squares will be added.${_forWall == null ? '' : ' It will be assigned to ${_forWall!.name}.'}',
        action: 'Add Grid');
    if (ok) await _save();
  }

  @override
  void dispose() {
    for (final c in [_name, _columns, _rows, _size]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; });
    final service = Session.container.perimeter;
    final property = Session.property!;
    try {
      final editing = widget.editing;
      final grid = editing == null
          ? await service.createGrid(_name.text, _columns.text, _rows.text, _size.text, property)
          : await service.updateGrid(editing, _name.text, _columns.text, _rows.text, _size.text, property);
      if (widget.assignToWallId != null) {
        final wall = (await service.walls(property)).firstWhere((w) => w.id == widget.assignToWallId);
        await service.assignGrid(grid.id, wall, property);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirm(context, title: 'Delete ${widget.editing!.name}?', message: 'The laser grid is removed from this property.', action: 'Delete', destructive: true);
    if (!ok) return;
    setState(() { _busy = true; _error = null; });
    try {
      await Session.container.perimeter.deleteGrid(widget.editing!, Session.property!);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    TextInputType number = const TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
      appBar: AppBar(title: Text(widget.editing == null ? 'Add Laser Grid' : 'Edit Laser Grid')),
      body: SafeArea(
        child: ScreenBody(children: [
          const SectionHeader('Grid'),
          FormCard(children: [
            LabeledFieldRow(label: 'Name', controller: _name, hint: 'Laser Grid 1', fieldKey: const Key('grid-name')),
            LabeledFieldRow(label: 'Columns', controller: _columns, hint: '10', keyboard: number, onChanged: (_) => setState(() {}), fieldKey: const Key('grid-columns')),
            LabeledFieldRow(label: 'Rows', controller: _rows, hint: '10', keyboard: number, onChanged: (_) => setState(() {}), fieldKey: const Key('grid-rows')),
            LabeledFieldRow(label: 'Square size (m)', controller: _size, hint: '3', keyboard: number, onChanged: (_) => setState(() {}), fieldKey: const Key('grid-size')),
          ]),
          const FootnoteText('Enter the grid as installed: how many laser squares there are and the real size of one square. The drone navigates square by square.'),
          const SectionHeader('Physical size'),
          FormCard(children: [
            ValueRow(title: 'Grid area', value: '${meters(_cols * _metres)} m × ${meters(_rowCount * _metres)} m', chevron: false),
            ValueRow(title: 'Total squares', value: '${_cols * _rowCount}', chevron: false),
            if (_forWall != null) ValueRow(title: 'Used by', value: _forWall!.name, chevron: false),
          ]),
          FootnoteText(_coverage),
          const SectionHeader('Preview'),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                for (var i = 0; i < _cols.clamp(0, 10); i++)
                  Expanded(
                    child: Container(
                      height: 28,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: context.colors.videoBase.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(4)),
                      child: Text('$i', style: TextStyle(fontSize: 11, color: context.colors.secondaryText)),
                    ),
                  ),
              ]),
              const SizedBox(height: 8),
              Text('Row 0, columns 0-${_cols > 0 ? _cols - 1 : 0} · ${meters(_metres)} m squares', style: TextStyle(fontSize: 12, color: context.colors.secondaryText)),
            ]),
          ),
          ErrorText(_error),
          if (widget.editing == null)
            PrimaryButton(title: 'Save Grid', loading: _busy, onPressed: _ask)
          else ...[
            PrimaryButton(title: 'Save Changes', loading: _busy, onPressed: _save),
            if (widget.usedBy.isEmpty)
              DangerButton(title: 'Delete Grid', onPressed: _busy ? null : _delete)
            else
              FootnoteText('Used by ${widget.usedBy.join(', ')}. A grid in use cannot be deleted, or made so small that a linked square or the camera falls outside it.'),
          ],
        ]),
      ),
    );
  }
}

// Choose the laser grid of a wall and link each cell to the squares the drone visits.
class MappingScreen extends StatefulWidget {
  const MappingScreen({super.key, required this.wallId});
  final String wallId;

  @override
  State<MappingScreen> createState() => _MappingScreenState();
}

class _MappingScreenState extends State<MappingScreen> {
  List<Wall> _walls = [];
  List<LaserGrid> _grids = [];
  List<Camera> _cameras = [];
  late String _wallId = widget.wallId; // the wall chosen in the dropdown
  String? _error;

  Wall? get _wall => _walls.where((w) => w.id == _wallId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final property = Session.property!;
      final walls = await Session.container.perimeter.walls(property);
      final grids = await Session.container.perimeter.grids(property);
      final cameras = await Session.container.cameras.cameras(property);
      if (mounted) setState(() { _walls = walls; _grids = grids; _cameras = cameras; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _assign(LaserGrid grid) async {
    final wall = _wall!;
    if (wall.laserGridId != null && wall.laserGridId != grid.id && wall.cells.any((c) => c.isLinked)) {
      final ok = await confirm(context, title: 'Change laser grid?', message: 'The links of every cell of ${wall.name} are removed, because they belong to the old grid.', action: 'Change');
      if (!ok) return;
    }
    try {
      await Session.container.perimeter.assignGrid(grid.id, wall, Session.property!);
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final wall = _wall;
    if (wall == null) return Scaffold(appBar: AppBar(title: const Text('Laser Grid')), body: Center(child: _error == null ? const CircularProgressIndicator() : ErrorText(_error)));
    final grid = _grids.where((g) => g.id == wall.laserGridId).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Wall-to-Laser Mapping')),
      body: SafeArea(
        child: ScreenBody(onRefresh: _load, children: [
          const SectionHeader('Wall to map'),
          FormCard(children: [
            ListTile(
              title: const Text('Wall'),
              trailing: DropdownButton<String>(
                key: const Key('mapping-wall'),
                value: wall.id,
                underline: const SizedBox.shrink(),
                items: [for (final w in _walls) DropdownMenuItem(value: w.id, child: Text('${w.name} · ${w.statusText}'))],
                onChanged: (id) => setState(() => _wallId = id!),
              ),
            ),
          ]),
          WallPicture(wall: wall, camera: _cameras.where((c) => c.id == wall.cameraId).firstOrNull, chip: '${wall.name} cells'),
          const SectionHeader('Laser grid for this wall'),
          if (_grids.isEmpty)
            const EmptyCard(title: 'No laser grids yet', message: 'Add a laser grid first.')
          else
            FormCard(children: [
              for (final g in _grids)
                ListTile(
                  key: Key('pick-grid-${g.name}'),
                  title: Text(g.name),
                  subtitle: Text(g.sizeText),
                  trailing: wall.laserGridId == g.id ? Icon(Icons.check, color: context.accent) : null,
                  onTap: () => _assign(g),
                ),
            ]),
          SecondaryButton(
            title: 'Add Laser Grid',
            onPressed: () async {
              await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => AddGridScreen(suggestedName: 'Laser Grid ${_grids.length + 1}', assignToWallId: wall.id)));
              await _load();
            },
          ),
          if (grid != null) ...[
            const SectionHeader('Camera position'),
            _cameraGrid(wall, grid),
            FootnoteText(wall.cameraSquare == null
                ? "Tap the square where this wall's camera stands. Row 0 is nearest the wall."
                : 'The camera stands at (${wall.cameraSquare!.label}). Tap another square to move it. Row 0 is nearest the wall.'),
            const SectionHeader('Link each cell to laser squares'),
            if (wall.cells.isEmpty) const EmptyCard(title: 'No cells yet', message: 'Mark the wall cells first.'),
            if (wall.cells.isNotEmpty)
              FormCard(children: [
                for (final c in wall.cells)
                  ValueRow(
                    title: '${c.label} · ${wall.rangeText(c)}',
                    value: c.isLinked ? '${c.route.length} squares' : 'Not linked',
                    valueColor: c.isLinked ? context.colors.success : context.colors.warning,
                    showDot: true,
                    onTap: () async {
                      await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => LinkCellScreen(wallId: wall.id, cellId: c.id, grid: grid, allWalls: _walls)));
                      await _load();
                    },
                  ),
              ]),
          ],
          if (grid != null && wall.isMapped)
            PrimaryButton(title: 'Validate Links', onPressed: () => Navigator.push<void>(context, MaterialPageRoute(builder: (_) => ValidationScreen(wall: wall, grid: grid)))),
          if (grid != null && !wall.isMapped)
            Text(wall.areCellsLinked ? "Set the camera's position on the grid before turning detection on." : 'Link every cell before turning detection on.',
                style: TextStyle(fontSize: 13, color: context.colors.warning)),
          ErrorText(_error),
        ]),
      ),
    );
  }

  // Where this wall's camera stands: one tap on a square saves it.
  Widget _cameraGrid(Wall wall, LaserGrid grid) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
        child: Column(children: [
          for (var row = 0; row < grid.rows; row++)
            Row(children: [
              for (var col = 0; col < grid.columns; col++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: GestureDetector(
                        key: Key('cam-$row-$col'),
                        onTap: () => _setCamera(GridSquare(row, col)),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: wall.cameraSquare == GridSquare(row, col) ? context.colors.success : context.colors.videoBase.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: context.colors.border),
                          ),
                          child: Text(wall.cameraSquare == GridSquare(row, col) ? 'Cam' : '',
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
        ]),
      );

  Future<void> _setCamera(GridSquare square) async {
    try {
      await Session.container.perimeter.setCameraSquare(square, _wall!, Session.property!);
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }
}

// Tap the laser squares the drone flies over to reach this cell, in the order it visits them.
class LinkCellScreen extends StatefulWidget {
  const LinkCellScreen({super.key, required this.wallId, required this.cellId, required this.grid, required this.allWalls});
  final String wallId;
  final String cellId;
  final LaserGrid grid;
  final List<Wall> allWalls;

  @override
  State<LinkCellScreen> createState() => _LinkCellScreenState();
}

class _LinkCellScreenState extends State<LinkCellScreen> {
  late final Wall _wall = widget.allWalls.firstWhere((w) => w.id == widget.wallId);
  late final WallCell _cell = _wall.cells.firstWhere((c) => c.id == widget.cellId);
  late List<GridSquare> _route = [..._cell.route];
  late final Map<GridSquare, String> _used = Session.container.perimeter.squaresInUse(widget.grid.id, widget.cellId, widget.allWalls, thisWallId: widget.wallId);
  bool _busy = false;
  String? _error;

  void _toggle(GridSquare s) {
    if (_used.containsKey(s)) return;
    setState(() => _route = _route.contains(s) ? (_route.where((x) => x != s).toList()) : [..._route, s]);
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; });
    try {
      await Session.container.perimeter.saveRoute(_route, widget.cellId, _wall, widget.allWalls, Session.property!);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clear() async {
    setState(() { _busy = true; _error = null; });
    try {
      await Session.container.perimeter.clearRoute(widget.cellId, _wall, Session.property!);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.grid;
    return Scaffold(
      appBar: AppBar(title: Text('Link ${_cell.label}')),
      body: SafeArea(
        child: ScreenBody(children: [
          FormCard(children: [
            ValueRow(title: 'Cell', value: '${_wall.name} / ${_cell.label} · ${_wall.rangeText(_cell)}', chevron: false),
            ValueRow(title: 'Laser grid', value: '${g.name} · ≈ ${(_cell.lengthMeters / g.squareSize).ceil()} squares needed', chevron: false),
            ValueRow(title: 'Route', value: _route.isEmpty ? 'None' : _route.map((s) => '(${s.label})').join(' → '), chevron: false),
          ]),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
            child: Column(children: [
              Text('— wall side —', style: TextStyle(fontSize: 12, color: context.colors.secondaryText)),
              const SizedBox(height: 6),
              for (var row = 0; row < g.rows; row++)
                Row(children: [
                  for (var col = 0; col < g.columns; col++) Expanded(child: _square(GridSquare(row, col))),
                ]),
            ]),
          ),
          const FootnoteText('Tap squares in visiting order; numbers show the order. Dimmed squares are linked to another cell (letter) or wall (dot). Row 0 is nearest the wall.'),
          ErrorText(_error),
          Row(children: [
            Expanded(child: SecondaryButton(title: 'Clear', onPressed: _busy ? null : () => setState(() => _route = []))),
            const SizedBox(width: 12),
            Expanded(child: PrimaryButton(title: 'Save Link', loading: _busy, onPressed: _route.isEmpty ? null : _save)),
          ]),
          if (_cell.isLinked) SecondaryButton(title: 'Remove Link', destructive: true, onPressed: _busy ? null : _clear),
        ]),
      ),
    );
  }

  Widget _square(GridSquare s) {
    final order = _route.indexOf(s);
    final taken = _used[s];
    final chosen = order >= 0;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: AspectRatio(
        aspectRatio: 1,
        child: GestureDetector(
          key: Key('sq-${s.row}-${s.column}'),
          onTap: () => _toggle(s),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: chosen ? context.accent : (taken != null ? context.colors.border : context.colors.videoBase.withValues(alpha: 0.08)),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: context.colors.border),
            ),
            child: Text(
              chosen ? '${order + 1}' : (taken ?? ''),
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: chosen ? Colors.white : context.colors.secondaryText),
            ),
          ),
        ),
      ),
    );
  }
}

// Checks that every cell has a route and that no square is shared.
class ValidationScreen extends StatefulWidget {
  const ValidationScreen({super.key, required this.wall, required this.grid});
  final Wall wall;
  final LaserGrid grid;

  @override
  State<ValidationScreen> createState() => _ValidationScreenState();
}

class _ValidationScreenState extends State<ValidationScreen> {
  late String? _cellId = widget.wall.cells.firstOrNull?.id;

  // Squares that appear in more than one cell.
  int get _conflicts {
    final seen = <GridSquare>{};
    final twice = <GridSquare>{};
    for (final c in widget.wall.cells) {
      for (final s in c.route) {
        if (!seen.add(s)) twice.add(s);
      }
    }
    return twice.length;
  }

  String _route(List<GridSquare> r) => r.isEmpty ? 'None' : (r.length == 1 ? '(${r.first.label})' : '(${r.first.label}) → (${r.last.label})');

  @override
  Widget build(BuildContext context) {
    final wall = widget.wall;
    final grid = widget.grid;
    final conflicts = _conflicts;
    final valid = wall.isMapped && conflicts == 0;
    final cell = wall.cells.where((c) => c.id == _cellId).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Validation')),
      body: SafeArea(
        child: ScreenBody(children: [
          if (wall.cells.length > 1)
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [for (final c in wall.cells) ButtonSegment(value: c.id, label: Text(c.label))],
              selected: {cell?.id ?? wall.cells.first.id},
              onSelectionChanged: (s) => setState(() => _cellId = s.first),
            ),
          WallPicture(wall: wall, highlightedCellId: cell?.id, chip: '${wall.name} / ${cell?.label ?? ''} highlighted'),
          SectionHeader('${wall.name} links'),
          FormCard(children: [
            for (final c in wall.cells)
              TwoLineRow(
                title: '${c.label} · ${wall.rangeText(c)}',
                subtitle: '${c.route.length} squares · ≈ ${meters(c.route.length * grid.squareSize)} m of laser coverage',
                trailing: Text(_route(c.route), style: TextStyle(color: context.colors.secondaryText)),
              ),
            ValueRow(title: 'Conflicts', value: conflicts == 0 ? 'None' : '$conflicts', valueColor: conflicts == 0 ? context.colors.success : context.colors.danger, chevron: false),
            ValueRow(title: 'Status', value: valid ? 'Valid' : 'Needs attention', valueColor: valid ? context.colors.success : context.colors.warning, showDot: true, chevron: false),
          ]),
          FootnoteText(valid ? 'Every cell has a laser route and no square is shared. Ready to activate.' : 'Every cell needs a laser route, and no square can be shared between cells.'),
          if (cell != null) ...[
            SectionHeader('${cell.label} laser squares'),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
              child: Column(children: [
                for (var row = 0; row < grid.rows; row++)
                  Row(children: [
                    for (var col = 0; col < grid.columns; col++)
                      Expanded(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: Container(
                            margin: const EdgeInsets.all(1),
                            decoration: BoxDecoration(
                              color: cell.route.contains(GridSquare(row, col)) ? context.accent : context.colors.videoBase.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ),
                  ]),
              ]),
            ),
          ],
          PrimaryButton(title: 'Done', onPressed: () => Navigator.pop(context)),
        ]),
      ),
    );
  }
}
