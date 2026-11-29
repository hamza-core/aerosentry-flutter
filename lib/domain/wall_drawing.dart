import 'dart:math';

import 'perimeter.dart';

// DOMAIN - drawing a wall on a camera picture (the same rules as the web and iOS apps). Each edge is a line through
// 2 to 100 points that follows the wall: first the TOP edge, then the BOTTOM edge. An object that never changes:
// every action returns a new one.

enum WallEdge { top, bottom }

class WallDrawing {
  const WallDrawing({this.top = const [], this.bottom = const [], this.current = WallEdge.top});
  final List<NormalizedPoint> top;
  final List<NormalizedPoint> bottom;
  final WallEdge current; // the edge that is being tapped

  // A saved outline, to change it again.
  factory WallDrawing.from(WallAnnotation a) => WallDrawing(top: [...a.top], bottom: [...a.bottom], current: WallEdge.bottom);

  bool get canFinishTop => current == WallEdge.top && WallAnnotation.isValidEdge(top);
  bool get isReady => current == WallEdge.bottom && WallAnnotation.isValidEdge(top) && WallAnnotation.isValidEdge(bottom);
  List<NormalizedPoint> pointsOf(WallEdge edge) => edge == WallEdge.top ? top : bottom;

  String get hint {
    if (current == WallEdge.top) {
      return top.length < WallAnnotation.minEdgePoints
          ? 'Tap along the TOP edge of the wall (at least 2 points)'
          : 'Add more points where the edge bends, or press "Top Edge Done"';
    }
    return bottom.length < WallAnnotation.minEdgePoints ? 'Now tap along the BOTTOM edge (at least 2 points)' : 'Add more points, or drag a point to adjust it';
  }

  WallDrawing _with(WallEdge edge, List<NormalizedPoint> points) =>
      edge == WallEdge.top ? WallDrawing(top: points, bottom: bottom, current: current) : WallDrawing(top: top, bottom: points, current: current);

  WallDrawing tap(NormalizedPoint p) {
    final points = pointsOf(current);
    return points.length >= WallAnnotation.maxEdgePoints ? this : _with(current, [...points, p]);
  }

  WallDrawing move(WallEdge edge, int index, NormalizedPoint p) {
    final points = [...pointsOf(edge)];
    if (index < 0 || index >= points.length) return this;
    points[index] = p;
    return _with(edge, points);
  }

  WallDrawing finishTop() => canFinishTop ? WallDrawing(top: top, bottom: bottom, current: WallEdge.bottom) : this;

  // Takes back the last point; with no bottom point left it goes back to the top edge.
  WallDrawing undo() {
    if (current == WallEdge.bottom && bottom.isEmpty) return WallDrawing(top: top, bottom: bottom, current: WallEdge.top);
    final points = pointsOf(current);
    return points.isEmpty ? this : _with(current, points.sublist(0, points.length - 1));
  }

  // The outline to save, or null when it is not finished. A plain 2-point edge is stored left to right, whichever end
  // was tapped first; a longer edge keeps the tapping order, so it can follow corners and steps.
  WallAnnotation? annotation(int frameWidth, int frameHeight) {
    if (!isReady) return null;
    double rounded(double v) => (v * 100000).round() / 100000;
    List<NormalizedPoint> stored(List<NormalizedPoint> edge) {
      final list = [...edge];
      if (list.length == 2) list.sort((a, b) => a.x.compareTo(b.x));
      return [for (final p in list) NormalizedPoint(rounded(p.x), rounded(p.y))];
    }

    final result = WallAnnotation(top: stored(top), bottom: stored(bottom), frameWidth: frameWidth, frameHeight: frameHeight);
    return result.isComplete ? result : null;
  }

  // The area between the two edges, for drawing: along the top, then back along the bottom. The bottom edge may have
  // been tapped in either direction, so it is walked starting from the end nearest to where the top edge finishes.
  static List<NormalizedPoint> outline(List<NormalizedPoint> top, List<NormalizedPoint> bottom) {
    if (top.length < 2 || bottom.length < 2) return const [];
    final from = top.last;
    double distance(NormalizedPoint p) => sqrt(pow(p.x - from.x, 2) + pow(p.y - from.y, 2));
    final startsNear = distance(bottom.first) <= distance(bottom.last);
    return [...top, ...(startsNear ? bottom : bottom.reversed)];
  }
}
