import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../../domain/perimeter.dart';
import '../session.dart';
import 'picture_canvas.dart';

// Annotating a wall: the administrator draws where the wall is on a real picture from its camera.
// Tap 4 points in this order: the TOP edge left end, the TOP edge right end, then the BOTTOM edge left end and the
// BOTTOM edge right end. Drag a point to refine it. The intrusion model works from exactly these lines.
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
  static const _steps = [
    'Tap the TOP edge of the wall, at its LEFT end',
    'Tap the TOP edge of the wall, at its RIGHT end',
    'Tap the BOTTOM edge of the wall, at its LEFT end',
    'Tap the BOTTOM edge of the wall, at its RIGHT end',
  ];
  static const _labels = ['TL', 'TR', 'BL', 'BR'];

  List<NormalizedPoint> _points = [];
  CameraSnapshot? _shot;
  bool _loading = true;
  bool _saving = false;
  String? _loadError;
  String? _error;

  @override
  void initState() {
    super.initState();
    final a = widget.wall?.annotation;
    if (a != null && a.isComplete) _points = [...a.top, ...a.bottom];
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

  bool get _complete => _points.length == 4 && _shot != null;

  // Each edge is stored left to right, whichever order the two points were tapped in.
  WallAnnotation get _annotation {
    final top = _points.sublist(0, 2)..sort((a, b) => a.x.compareTo(b.x));
    final bottom = _points.sublist(2, 4)..sort((a, b) => a.x.compareTo(b.x));
    return WallAnnotation(top: top, bottom: bottom, frameWidth: _shot!.width, frameHeight: _shot!.height);
  }

  Future<void> _save() async {
    setState(() { _saving = true; _error = null; });
    final service = Session.container.perimeter;
    final property = Session.property!;
    try {
      if (widget.wall == null) {
        final wall = await service.createWall(widget.name, widget.camera.id, _annotation, property);
        if (mounted) Navigator.pop(context, wall); // the caller opens the cell editor
      } else {
        final wall = await service.saveAnnotation(_annotation, widget.wall!, property);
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
    final paths = <CanvasPath>[
      if (_points.length >= 2) CanvasPath(_points.sublist(0, 2), color: Theme.of(context).colorScheme.primary),
      if (_points.length == 4) ...[
        CanvasPath(_points.sublist(2, 4), color: Theme.of(context).colorScheme.primary),
        CanvasPath([_points[0], _points[1], _points[3], _points[2]], closed: true, fill: true, color: Theme.of(context).colorScheme.primary, width: 1),
      ],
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
              handles: [for (var i = 0; i < _points.length; i++) CanvasHandle('$i', _points[i], _labels[i])],
              hint: _points.length < 4 ? _steps[_points.length] : 'Drag a point to adjust it',
              onTap: (p) => setState(() { if (_points.length < 4) _points = [..._points, p]; }),
              onDrag: (id, p) => setState(() => _points[int.parse(id)] = p),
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
          FormCard(children: [
            for (var i = 0; i < 4; i++)
              ValueRow(
                title: '${i + 1} · ${_steps[i].replaceFirst('Tap the ', '')}',
                value: i < _points.length ? 'Marked' : 'Not set',
                valueColor: i < _points.length ? context.colors.success : context.colors.warning,
                chevron: false,
              ),
          ]),
          ErrorText(_error),
          SecondaryButton(title: 'Reset Points', onPressed: () => setState(() => _points = [])),
          PrimaryButton(title: widget.wall == null ? 'Save Wall & Mark Cells' : 'Save Annotation', loading: _saving, onPressed: _complete ? _save : null),
        ]),
      ),
    );
  }
}
