import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../domain/camera.dart';
import 'camera_live_screen.dart';
import 'live_video.dart';

// A camera's live picture as a tile (name at the bottom, LIVE badge on top). Tap to open it full size.
class CameraTile extends StatelessWidget {
  const CameraTile({super.key, required this.camera, this.aspect = 4 / 3, this.compact = false});
  final Camera camera;
  final double aspect;
  final bool compact; // smaller text, for the two-per-row tiles

  @override
  Widget build(BuildContext context) => InkWell(
        key: Key('tile-${camera.name}'),
        onTap: () => Navigator.push<void>(context, MaterialPageRoute(builder: (_) => CameraLiveScreen(camera: camera))),
        borderRadius: BorderRadius.circular(AppTheme.radius),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.radius),
          child: AspectRatio(
            aspectRatio: aspect,
            child: Stack(children: [
              Positioned.fill(child: LiveVideo(camera: camera)),
              Positioned(
                left: 8, top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: context.colors.danger, borderRadius: BorderRadius.circular(4)),
                  child: Text('LIVE', style: TextStyle(color: Colors.white, fontSize: compact ? 9 : 11, fontWeight: FontWeight.bold)),
                ),
              ),
              Positioned(
                left: 8, bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(4)),
                  child: Text(camera.name, style: TextStyle(color: Colors.white, fontSize: compact ? 11 : 13, fontWeight: FontWeight.w600)),
                ),
              ),
            ]),
          ),
        ),
      );
}
