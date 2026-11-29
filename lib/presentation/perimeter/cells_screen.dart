import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../../domain/perimeter.dart';
import '../session.dart';
import 'grid_screens.dart';
import 'picture_canvas.dart';
import 'wall_picture.dart';

// Marking the wall cells: add a cell, tap its four corners on the picture, set its length.
// Corners are tapped in this order: top left, bottom left, top right, bottom right. Drag a corner to refine it.
class CellsScreen extends StatefulWidget {
  const CellsScreen({super.key, required this.wallId});
  final String wallId;

  @override
  State<CellsScreen> createState() => _CellsScreenState();
}

class _CellsScreenState extends State<CellsScreen> {
  Wall? _wall;
  List<WallCell> _cells = [];
  String? _selectedId;
  CameraSnapshot? _shot;
  final _length = TextEditingController();
  bool _saving = false;
  String? _error;
  String? _pictureNote;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _length.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final property = Session.property!;
      final walls = await Session.container.perimeter.walls(property);
      final wall = walls.firstWhere((w) => w.id == widget.wallId);
      if (!mounted) return;
      setState(() {
        _wall = wall;
        _cells = [for (final c in wall.cells) c.copy()];
        _select(_cells.firstOrNull?.id);
      });
      final camera = (await Session.container.cameras.cameras(property)).where((c) => c.id == wall.cameraId).firstOrNull;
      if (camera != null) {
        try {
          final shot = await Session.container.cameras.snapshot(camera, property);
          if (mounted) setState(() => _shot = shot);
        } catch (e) {
          if (mounted) setState(() => _pictureNote = 'No picture from the camera right now: $e');
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  WallCell? get _selected => _cells.where((c) => c.id == _selectedId).firstOrNull;

  void _select(String? id) {
    _selectedId = id;
    final c = _selected;
    _length.text = c == null ? '' : meters(c.lengthMeters);
  }

  void _addCell() => setState(() {
        var n = _cells.length + 1;
        while (_cells.any((c) => c.label == 'A$n')) {
          n++;
        }
        final cell = WallCell(id: 'new-${DateTime.now().microsecondsSinceEpoch}', label: 'A$n');
        _cells = [..._cells, cell];
        _select(cell.id);
      });

  void _tap(NormalizedPoint p) {
    final c = _selected;
    if (c == null || c.corners.length >= 4) return;
    setState(() => c.corners = [...c.corners, p]);
  }

  void _drag(String id, NormalizedPoint p) {
    final c = _selected;
    if (c == null) return;
    final i = int.parse(id);
    if (i < c.corners.length) setState(() => c.corners[i] = p);
  }

  String get _hint {
    final c = _selected;
    if (c == null) return 'Add a cell to start';
    if (c.corners.length < 4) return '${c.label}: tap ${CellCorner.values[c.corners.length].title.toLowerCase()}';
    return '${c.label}: drag a corner to adjust';
  }

  Future<void> _save() async {
    final len = _selected;
    if (len != null) len.lengthMeters = double.tryParse(_length.text.replaceAll(',', '.')) ?? len.lengthMeters;
    setState(() { _saving = true; _error = null; });
    try {
      final saved = await Session.container.perimeter.saveCells(_cells, _wall!, Session.property!);
      if (!mounted) return;
      // "Edit Cells" comes back here; "Done" and the next step leave the editor too.
      final editAgain = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CellsSummaryScreen(wall: saved)));
      if (!mounted) return;
      if (editAgain == true) {
        await _load();
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wall = _wall;
    if (wall == null) {
      return Scaffold(appBar: AppBar(title: const Text('Wall Cells')), body: Center(child: _error == null ? const CircularProgressIndicator() : ErrorText(_error)));
    }
    final selected = _selected;
    final accent = context.accent;
    final paths = <CanvasPath>[
      for (final c in _cells)
        if (c.corners.length == 4)
          CanvasPath([c.corners[0], c.corners[2], c.corners[3], c.corners[1]], closed: true, fill: c.id == _selectedId, dashed: c.id == _selectedId, color: c.id == _selectedId ? accent : Colors.white),
    ];
    final labels = [
      for (final c in _cells)
        if (c.corners.length == 4)
          CanvasLabel(c.label, NormalizedPoint(c.corners.map((p) => p.x).reduce((a, b) => a + b) / 4, c.corners.map((p) => p.y).reduce((a, b) => a + b) / 4), highlighted: c.id == _selectedId),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Wall Cells')),
      body: SafeArea(
        child: ScreenBody(children: [
          PictureCanvas(
            image: _shot == null ? null : Uint8List.fromList(_shot!.jpeg),
            ratio: _shot == null ? 16 / 9 : _shot!.width / _shot!.height,
            paths: paths,
            labels: labels,
            handles: [if (selected != null) for (var i = 0; i < selected.corners.length; i++) CanvasHandle('$i', selected.corners[i], CellCorner.values[i].short)],
            hint: _hint,
            onTap: _tap,
            onDrag: _drag,
          ),
          if (_pictureNote != null) FootnoteText(_pictureNote!),
          SectionHeader('${wall.name} · ${_cells.length} ${_cells.length == 1 ? 'cell' : 'cells'}'),
          if (_cells.isEmpty)
            const EmptyCard(title: 'No cells yet', message: 'Add a cell, then mark it on the image.')
          else
            FormCard(children: [
              for (final c in _cells)
                ListTile(
                  key: Key('cell-${c.label}'),
                  title: Text(c.label, style: const TextStyle(fontSize: 18)),
                  subtitle: Text('${meters(c.lengthMeters)} m · ${c.corners.length} corners marked'),
                  trailing: c.id == _selectedId ? Icon(Icons.check, color: accent) : null,
                  onTap: () => setState(() {
                    // keep the length typed for the cell we are leaving
                    final leaving = _selected;
                    if (leaving != null) leaving.lengthMeters = double.tryParse(_length.text.replaceAll(',', '.')) ?? leaving.lengthMeters;
                    _select(c.id);
                  }),
                ),
            ]),
          const FootnoteText('Two strips of masking tape are fixed on the real wall a measured distance apart. Use them as cell boundaries so the cell between them has that exact length. Tap a cell to select it, then tap its four corners on the image in this order: top left, bottom left, top right, bottom right. Drag a corner to refine it. Keep the camera fixed.'),
          if (selected != null) ...[
            SectionHeader('${selected.label} details'),
            FormCard(children: [
              LabeledFieldRow(label: 'Length (m)', controller: _length, hint: '10', keyboard: const TextInputType.numberWithOptions(decimal: true), fieldKey: const Key('cell-length')),
              for (final corner in CellCorner.values)
                ValueRow(
                  title: '${corner.index + 1} · ${corner.title}',
                  value: corner.index < selected.corners.length ? 'Marked' : 'Not set',
                  valueColor: corner.index < selected.corners.length ? context.colors.success : context.colors.warning,
                  chevron: false,
                ),
            ]),
            Row(children: [
              Expanded(child: SecondaryButton(title: 'Redo ${selected.label}', onPressed: () => setState(() => selected.corners = []))),
              const SizedBox(width: 12),
              Expanded(child: SecondaryButton(title: 'Delete ${selected.label}', destructive: true, onPressed: () => setState(() { _cells = _cells.where((c) => c.id != selected.id).toList(); _select(_cells.firstOrNull?.id); }))),
            ]),
          ],
          SecondaryButton(title: 'Add Cell', onPressed: _addCell),
          ErrorText(_error),
          PrimaryButton(title: 'Save Cells', loading: _saving, onPressed: _cells.isEmpty ? null : _save),
        ]),
      ),
    );
  }
}

// Shown after saving: the calibrated wall.
class CellsSummaryScreen extends StatefulWidget {
  const CellsSummaryScreen({super.key, required this.wall});
  final Wall wall;

  @override
  State<CellsSummaryScreen> createState() => _CellsSummaryScreenState();
}

class _CellsSummaryScreenState extends State<CellsSummaryScreen> {
  Camera? _camera;

  @override
  void initState() {
    super.initState();
    Session.container.cameras.cameras(Session.property!).then((all) {
      if (mounted) setState(() => _camera = all.where((c) => c.id == widget.wall.cameraId).firstOrNull);
    }).catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final wall = widget.wall;
    return Scaffold(
      appBar: AppBar(title: const Text('Wall Cells'), automaticallyImplyLeading: false, actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Done')),
      ]),
      body: SafeArea(
        child: ScreenBody(children: [
          WallPicture(wall: wall, camera: _camera, chip: 'Calibrated boundary'),
          SectionHeader(wall.name),
          FormCard(children: [
            ValueRow(title: 'Camera', value: _camera?.name ?? 'Not assigned', chevron: false),
            for (final c in wall.cells) ValueRow(title: c.label, value: '${wall.rangeText(c)} · ${meters(c.lengthMeters)} m', chevron: false),
          ]),
          FootnoteText('${wall.cells.length} marked ${wall.cells.length == 1 ? 'cell' : 'cells'} covering ${meters(wall.totalLength)} m.'),
          PrimaryButton(
            title: 'Next: Add Laser Grid',
            onPressed: () async {
              final grids = await Session.container.perimeter.grids(Session.property!);
              if (!context.mounted) return;
              await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => AddGridScreen(suggestedName: 'Laser Grid ${grids.length + 1}', assignToWallId: wall.id)));
              if (context.mounted) Navigator.pop(context, false);
            },
          ),
          SecondaryButton(title: 'Edit Cells', onPressed: () => Navigator.pop(context, true)),
        ]),
      ),
    );
  }
}
