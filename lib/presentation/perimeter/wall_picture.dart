import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../domain/camera.dart';
import '../../domain/perimeter.dart';
import '../cameras/live_video.dart';
import 'picture_canvas.dart';

// The camera picture of a wall with its cells drawn on top. With a camera it is the live video; the shape follows the
// picture the wall was drawn on, so the cells sit where they were marked.
class WallPicture extends StatelessWidget {
  const WallPicture({super.key, required this.wall, this.camera, this.chip, this.highlightedCellId});
  final Wall wall;
  final Camera? camera;
  final String? chip;
  final String? highlightedCellId;

  @override
  Widget build(BuildContext context) {
    final a = wall.annotation;
    final ratio = a != null && a.frameWidth > 0 && a.frameHeight > 0 ? a.frameWidth / a.frameHeight : 16 / 9;
    final marked = [for (final c in wall.cells) if (c.isMarked) c];
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.radius),
      child: AspectRatio(
        aspectRatio: ratio,
        child: Stack(fit: StackFit.expand, children: [
          if (camera != null) LiveVideo(camera: camera!) else Container(color: context.colors.videoBase, child: const Icon(Icons.videocam, size: 48, color: Colors.white24)),
          IgnorePointer(child: CellOverlay(cells: marked, highlightedCellId: highlightedCellId)),
          if (chip != null)
            Positioned(
              left: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(4)),
                child: Text(chip!, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ),
        ]),
      ),
    );
  }
}
