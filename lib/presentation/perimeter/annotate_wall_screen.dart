import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../../domain/perimeter.dart';
import '../../domain/wall_drawing.dart';
import '../session.dart';
import 'picture_canvas.dart';

// Annotating a wall: the administrator draws where the wall is on a real picture from its camera: points along its TOP
// edge, "Top Edge Done", then points along its BOTTOM edge (2 to 100 each). Drag a point to refine it. The rules are in
// domain/wall_drawing.dart; the intrusion model works from exactly these lines.
//
// `wall` null  = a new wall named `name`, created when this is saved (it then opens the cell editor).
// `wall` given = draw an existing wall again.
class AnnotateWallScreen extends StatefulWidget {
  const AnnotateWallScreen({super.key, required this.camera, this.name = '', this.wall});
  final Camera camera;
  final String name;
  final Wall? wall;

  @override
  State<AnnotateWallScreen> createState() => _AnnotateWallScreenState();
}

class _AnnotateWallScreenState extends State<AnnotateWallScreen> {
  WallDrawing _drawing = const WallDrawing();
  CameraSnapshot? _shot;
  bool _loading = true;
  bool _saving = false;
  String? _loadError;
  String? _error;

  @override
  void initState() {
    super.initState();
    final a = widget.wall?.annotation;
    if (a != null && a.isComplete) _drawing = WallDrawing.from(a);
    _loadPicture();
  }

  Future<void> _loadPicture() async {
    setState(() { _loading = true; _loadError = null; });
    try {
      final shot = await Session.container.cameras.snapshot(widget.camera, Session.property!);
      if (mounted) setState(() => _shot = shot);
    } catch (e) {
      if (mounted) setState(() => _loadError = e.toString());
    }
    if (mounted) setState(() => _loading = false);
  }

  WallAnnotation? get _annotation => _shot == null ? null : _drawing.annotation(_shot!.width, _shot!.height);

  Future<void> _save() async {
    setState(() { _saving = true; _error = null; });
    final service = Session.container.perimeter;
    final property = Session.property!;
    try {
      if (widget.wall == null) {
        final wall = await service.createWall(widget.name, widget.camera.id, _annotation, property);
        if (mounted) Navigator.pop(context, wall); // the caller opens the cell editor
      } else {
        final wall = await service.saveAnnotation(_annotation!, widget.wall!, property);
        if (mounted) Navigator.pop(context, wall);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shot = _shot;
    final accent = Theme.of(context).colorScheme.primary;
    final area = WallDrawing.outline(_drawing.top, _drawing.bottom);
    final paths = <CanvasPath>[
      if (area.isNotEmpty) CanvasPath(area, closed: true, fill: true, color: accent, width: 1),
      if (_drawing.top.length >= 2) CanvasPath(_drawing.top, color: accent),
      if (_drawing.bottom.length >= 2) CanvasPath(_drawing.bottom, color: accent),
    ];
    final handles = [
      for (final edge in WallEdge.values)
        for (var i = 0; i < _drawing.pointsOf(edge).length; i++)
          CanvasHandle('${edge.name}-$i', _drawing.pointsOf(edge)[i], '${edge == WallEdge.top ? 'T' : 'B'}${i + 1}'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Annotate Wall')),
      body: SafeArea(
        child: ScreenBody(children: [
          if (shot != null)
            PictureCanvas(
              image: Uint8List.fromList(shot.jpeg),
              ratio: shot.width / shot.height,
              paths: paths,
              handles: handles,
              onTap: (p) => setState(() => _drawing = _drawing.tap(p)),
              onDrag: (id, p) => setState(() {
                final parts = id.split('-');
                _drawing = _drawing.move(WallEdge.values.byName(parts[0]), int.parse(parts[1]), p);
              }),
            )
          else
            Container(
              padding: const EdgeInsets.all(16),
              constraints: const BoxConstraints(minHeight: 200),
              decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(12)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (_loading) ...[
                  const CircularProgressIndicator(),
                  const SizedBox(height: 10),
                  const Text('Getting a picture from the camera...'),
                ] else ...[
                  Text(_loadError ?? 'No picture yet.', textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  SecondaryButton(title: 'Try Again', onPressed: _loadPicture),
                ],
              ]),
            ),
          SectionHeader(widget.wall == null ? 'Mark ${widget.name} on the picture' : 'Mark the wall again'),
          const FootnoteText('The system watches the wall between these lines. Mark the top edge and the bottom edge of the whole wall as you see it from this camera. Keep the camera and its picture size fixed afterwards: if the camera moves, mark the wall again.'),
          if (shot != null) Text(_drawing.hint, key: const Key('wall-hint'), style: TextStyle(fontWeight: FontWeight.w600, color: accent)),
          FormCard(children: [
            ValueRow(title: '1 · Top edge', value: '${_drawing.top.length} points', valueColor: WallAnnotation.isValidEdge(_drawing.top) ? context.colors.success : context.colors.warning, chevron: false),
            ValueRow(title: '2 · Bottom edge', value: '${_drawing.bottom.length} points', valueColor: WallAnnotation.isValidEdge(_drawing.bottom) ? context.colors.success : context.colors.warning, chevron: false),
          ]),
          if (_drawing.current == WallEdge.top) PrimaryButton(title: 'Top Edge Done', onPressed: _drawing.canFinishTop ? () => setState(() => _drawing = _drawing.finishTop()) : null),
          ErrorText(_error),
          SecondaryButton(title: 'Undo', onPressed: () => setState(() => _drawing = _drawing.undo())),
          SecondaryButton(title: 'Reset Points', onPressed: () => setState(() => _drawing = const WallDrawing())),
          PrimaryButton(title: widget.wall == null ? 'Save Wall & Mark Cells' : 'Save Annotation', loading: _saving, onPressed: _annotation != null ? _save : null),
        ]),
      ),
    );
  }
}
