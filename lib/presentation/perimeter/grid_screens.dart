import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/perimeter.dart';
import '../session.dart';

// Add a laser grid: columns, rows and the size of one square.
class AddGridScreen extends StatefulWidget {
  const AddGridScreen({super.key, required this.suggestedName, this.assignToWallId});
  final String suggestedName;
  final String? assignToWallId; // when given, the new grid is assigned to that wall

  @override
  State<AddGridScreen> createState() => _AddGridScreenState();
}

class _AddGridScreenState extends State<AddGridScreen> {
  late final _name = TextEditingController(text: widget.suggestedName);
  final _columns = TextEditingController(text: '5');
  final _rows = TextEditingController(text: '5');
  final _size = TextEditingController(text: '2');
  bool _busy = false;
  String? _error;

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
      final grid = await service.createGrid(_name.text, _columns.text, _rows.text, _size.text, property);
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

  @override
  Widget build(BuildContext context) {
    TextInputType number = const TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
      appBar: AppBar(title: const Text('Add Laser Grid')),
      body: SafeArea(
        child: ScreenBody(children: [
          FormCard(children: [
            LabeledFieldRow(label: 'Name', controller: _name, hint: 'Laser Grid 1', fieldKey: const Key('grid-name')),
            LabeledFieldRow(label: 'Columns', controller: _columns, hint: '1 to 30', keyboard: number, fieldKey: const Key('grid-columns')),
            LabeledFieldRow(label: 'Rows', controller: _rows, hint: '1 to 30', keyboard: number, fieldKey: const Key('grid-rows')),
            LabeledFieldRow(label: 'Square size (m)', controller: _size, hint: '2', keyboard: number, fieldKey: const Key('grid-size')),
          ]),
          const FootnoteText('The laser grid is painted on the floor in front of the wall. Row 0 is the row nearest the wall. The drone flies over the squares you link to each cell.'),
          ErrorText(_error),
          PrimaryButton(title: 'Save Laser Grid', loading: _busy, onPressed: _save),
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
  String? _error;

  Wall? get _wall => _walls.where((w) => w.id == widget.wallId).firstOrNull;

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
      if (mounted) setState(() { _walls = walls; _grids = grids; _error = null; });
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
      appBar: AppBar(title: Text('${wall.name} · Laser Grid')),
      body: SafeArea(
        child: ScreenBody(onRefresh: _load, children: [
          const SectionHeader('Laser grid'),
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
          ErrorText(_error),
        ]),
      ),
    );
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
          const FootnoteText('Row 0 is nearest the wall. Tap the squares in the order the drone should fly over them. Squares used by another cell are taken.'),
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
          FootnoteText(_route.isEmpty ? 'No squares chosen.' : 'Route: ${_route.map((s) => s.label).join(' → ')}'),
          ErrorText(_error),
          PrimaryButton(title: 'Save Link', loading: _busy, onPressed: _route.isEmpty ? null : _save),
          if (_cell.isLinked) SecondaryButton(title: 'Remove Link', destructive: true, onPressed: _clear),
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
