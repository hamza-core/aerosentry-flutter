import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../session.dart';
import 'add_camera_screen.dart';
import 'camera_live_screen.dart';

// The cameras of the property. Pull down to refresh. Admins add cameras here.
class CamerasScreen extends StatelessWidget {
  const CamerasScreen({super.key, required this.cameras, required this.loaded, required this.error, required this.onReload});
  final List<Camera> cameras;
  final bool loaded;
  final String? error;
  final Future<void> Function() onReload;

  @override
  Widget build(BuildContext context) {
    final isAdmin = Session.user!.isAdmin;
    return Scaffold(
      appBar: AppBar(title: const Text('Cameras'), actions: [
        if (isAdmin) TextButton(onPressed: () => openAddCamera(context, onReload), child: const Text('Add')),
      ]),
      body: ScreenBody(onRefresh: onReload, children: [
        if (error != null) ErrorText(error),
        if (loaded && cameras.isEmpty && error == null) ...[
          EmptyCard(title: 'No cameras configured', message: isAdmin ? 'Add a mobile camera or CCTV source to begin monitoring.' : 'Ask a security administrator to set up the cameras.'),
          FootnoteText(isAdmin ? 'Add a mobile camera or CCTV source to begin monitoring.' : 'A security administrator needs to add cameras.'),
        ],
        if (cameras.isNotEmpty) const SectionHeader('Sources'),
        if (cameras.isNotEmpty) FormCard(children: [
          for (final c in cameras)
            InkWell(
              key: Key('camera-${c.name}'),
              onTap: () async {
                await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => CameraLiveScreen(camera: c)));
                await onReload(); // it may have been edited or deleted
              },
              child: _CameraRow(camera: c),
            ),
        ]),
        if (isAdmin && cameras.isEmpty) PrimaryButton(title: 'Add Camera', onPressed: () => openAddCamera(context, onReload)),
      ]),
    );
  }
}

class _CameraRow extends StatelessWidget {
  const _CameraRow({required this.camera});
  final Camera camera;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Container(
            width: 56, height: 40,
            decoration: BoxDecoration(color: context.colors.videoBase, borderRadius: BorderRadius.circular(6)),
            child: const Icon(Icons.videocam, color: Colors.white38),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(camera.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
              Text(camera.subtitle, style: TextStyle(fontSize: 13, color: context.colors.secondaryText)),
              Text(camera.address, style: TextStyle(fontSize: 12, color: context.colors.secondaryText)),
            ]),
          ),
        ]),
      );
}
