import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../domain/perimeter.dart';

// A camera picture with lines and draggable points drawn on top (used to annotate a wall and to mark its cells).
// Everything is in 0..1 fractions of the picture, so it works at any size.

class CanvasPath {
  const CanvasPath(this.points, {this.closed = false, this.color = Colors.white, this.fill = false, this.width = 3, this.dashed = false});
  final List<NormalizedPoint> points;
  final bool closed;
  final Color color;
  final bool fill;
  final double width;
  final bool dashed;
}

class CanvasHandle {
  const CanvasHandle(this.id, this.point, this.label);
  final String id;
  final NormalizedPoint point;
  final String label; // for example "TL"
}

class CanvasLabel {
  const CanvasLabel(this.text, this.point, {this.highlighted = false});
  final String text;
  final NormalizedPoint point;
  final bool highlighted;
}

class PictureCanvas extends StatelessWidget {
  const PictureCanvas({
    super.key,
    this.image,
    this.ratio = 16 / 9,
    this.paths = const [],
    this.handles = const [],
    this.labels = const [],
    this.onTap,
    this.onDrag,
    this.hint,
  });

  final Uint8List? image;
  final double ratio;
  final List<CanvasPath> paths;
  final List<CanvasHandle> handles;
  final List<CanvasLabel> labels;
  final void Function(NormalizedPoint point)? onTap;
  final void Function(String id, NormalizedPoint point)? onDrag;
  final String? hint;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        child: AspectRatio(
          aspectRatio: ratio,
          child: LayoutBuilder(builder: (context, box) {
            final size = Size(box.maxWidth, box.maxHeight);
            Offset px(NormalizedPoint p) => Offset(p.x * size.width, p.y * size.height);
            NormalizedPoint norm(Offset o) => NormalizedPoint((o.dx / size.width).clamp(0.0, 1.0), (o.dy / size.height).clamp(0.0, 1.0));
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: onTap == null ? null : (d) => onTap!(norm(d.localPosition)),
              child: Stack(children: [
                Positioned.fill(
                  child: image == null
                      ? Container(color: context.colors.videoBase, child: const Icon(Icons.videocam, size: 48, color: Colors.white24))
                      : Image.memory(image!, fit: BoxFit.fill, gaplessPlayback: true),
                ),
                Positioned.fill(child: CustomPaint(painter: _Painter(paths))),
                for (final l in labels)
                  Positioned(
                    left: px(l.point).dx - 16,
                    top: px(l.point).dy - 10,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: l.highlighted ? context.accent : Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(4)),
                        child: Text(l.text, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                for (final h in handles)
                  Positioned(
                    left: px(h.point).dx - 16,
                    top: px(h.point).dy - 16,
                    child: GestureDetector(
                      onPanUpdate: onDrag == null
                          ? null
                          : (d) => onDrag!(h.id, norm(px(h.point) + d.delta)),
                      child: Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: context.accent, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                        child: Text(h.label, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                if (hint != null)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(4)),
                        child: Text(hint!, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
              ]),
            );
          }),
        ),
      );
}

class _Painter extends CustomPainter {
  _Painter(this.paths);
  final List<CanvasPath> paths;

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in paths) {
      if (p.points.length < 2) continue;
      final path = Path();
      for (var i = 0; i < p.points.length; i++) {
        final o = Offset(p.points[i].x * size.width, p.points[i].y * size.height);
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      if (p.closed) path.close();
      if (p.fill) canvas.drawPath(path, Paint()..color = p.color.withValues(alpha: 0.2));
      final stroke = Paint()
        ..color = p.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = p.width;
      if (p.dashed) {
        for (final metric in path.computeMetrics()) {
          var d = 0.0;
          while (d < metric.length) {
            canvas.drawPath(metric.extractPath(d, d + 8), stroke);
            d += 13;
          }
        }
      } else {
        canvas.drawPath(path, stroke);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Painter old) => true;
}

// Only the cells (outlines and names), with a see-through background: for drawing over live video.
class CellOverlay extends StatelessWidget {
  const CellOverlay({super.key, required this.cells, this.highlightedCellId});
  final List<WallCell> cells; // every one with its four corners
  final String? highlightedCellId;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final accent = context.accent;
        return Stack(children: [
          Positioned.fill(
            child: CustomPaint(painter: _Painter([
              // corners are stored top left, bottom left, top right, bottom right: draw them going round
              for (final c in cells)
                CanvasPath([c.corners[0], c.corners[2], c.corners[3], c.corners[1]],
                    closed: true, fill: c.id == highlightedCellId, color: c.id == highlightedCellId ? accent : Colors.white),
            ])),
          ),
          for (final c in cells)
            Positioned(
              left: c.corners.map((p) => p.x).reduce((a, b) => a + b) / 4 * box.maxWidth - 14,
              top: c.corners.map((p) => p.y).reduce((a, b) => a + b) / 4 * box.maxHeight - 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: c.id == highlightedCellId ? accent : Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(4)),
                child: Text(c.label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ),
        ]);
      });
}
