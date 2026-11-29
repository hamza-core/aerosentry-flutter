import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../session.dart';
import 'edit_camera_screen.dart';
import 'live_video.dart';

// One camera: its live picture and settings. An administrator can edit or delete it.
class CameraLiveScreen extends StatefulWidget {
  const CameraLiveScreen({super.key, required this.camera});
  final Camera camera;

  @override
  State<CameraLiveScreen> createState() => _CameraLiveScreenState();
}

class _CameraLiveScreenState extends State<CameraLiveScreen> {
  late Camera _camera = widget.camera;
  List<String> _usedBy = []; // names of the walls on this camera
  bool _wallsKnown = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadWalls();
  }

  Future<void> _loadWalls() async {
    try {
      final walls = await Session.container.perimeter.walls(Session.property!);
      if (mounted) setState(() { _usedBy = [for (final w in walls) if (w.cameraId == _camera.id) w.name]; _wallsKnown = true; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _edit() async {
    setState(() => _error = null);
    final changed = await Navigator.push<Camera>(
        context, MaterialPageRoute(builder: (_) => EditCameraScreen(camera: _camera, usedByWall: _usedBy.isNotEmpty)));
    if (changed != null && mounted) setState(() => _camera = changed);
  }

  Future<void> _delete() async {
    final ok = await confirm(context, title: 'Delete ${_camera.name}?', message: 'This cannot be undone.', action: 'Delete', destructive: true);
    if (!ok) return;
    setState(() { _busy = true; _error = null; });
    try {
      await Session.container.cameras.delete(_camera, Session.property!);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Scaffold(
      appBar: AppBar(title: Text(camera.name)),
      body: SafeArea(
        child: ScreenBody(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.radius),
            // a new address starts the video again
            child: AspectRatio(aspectRatio: 4 / 3, child: LiveVideo(key: ValueKey(camera.streamUrl), camera: camera)),
          ),
          FormCard(children: [
            ValueRow(title: 'Type', value: camera.source.title, chevron: false),
            ValueRow(title: 'Address', value: camera.address, chevron: false),
            if (camera.source != CameraSource.onvif) ValueRow(title: 'Stream', value: camera.streamUrl, chevron: false),
            ValueRow(title: 'Username', value: camera.username.isEmpty ? 'None' : camera.username, chevron: false),
            ValueRow(title: 'Used by', value: !_wallsKnown ? '…' : (_usedBy.isEmpty ? 'No wall' : _usedBy.join(', ')), chevron: false),
          ]),
          ErrorText(_error),
          if (Session.user!.isAdmin) ...[
            SecondaryButton(title: 'Edit Camera', onPressed: _busy ? null : _edit),
            SecondaryButton(title: 'Delete Camera', destructive: true, onPressed: _busy || !_wallsKnown || _usedBy.isNotEmpty ? null : _delete),
            if (_usedBy.isNotEmpty) const FootnoteText('A wall uses this camera. Delete that wall first, then delete the camera.'),
          ],
        ]),
      ),
    );
  }
}
