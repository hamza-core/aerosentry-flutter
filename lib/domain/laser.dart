// DOMAIN - the live laser grid and the drones flying over it (the same data the web app shows).
//
// The beams cut the ground into equal CELLS: 4 X beams and 4 Y beams make 5 x 5 cells.
// Numbers are DRONE coordinates: (0,0) is the cell in the corner the drone starts from (originCorner).
// Someone who cuts X beam x and Y beam y is in CELL (x, y), and the drone flies to the same cell.

class LaserPoint {
  const LaserPoint({required this.x, required this.y, required this.xMeters, required this.yMeters});
  final int x;
  final int y;
  final double xMeters; // the middle of the cell, measured from the drone's corner
  final double yMeters;

  factory LaserPoint.fromJson(Map<String, dynamic> j) => LaserPoint(
        x: j['x'] as int,
        y: j['y'] as int,
        xMeters: (j['xMeters'] as num).toDouble(),
        yMeters: (j['yMeters'] as num).toDouble(),
      );
}

// GET /laser-grids/live, and the "LaserState" message the server pushes on every change.
class LaserState {
  const LaserState({
    required this.gridId,
    required this.gridName,
    required this.columns,
    required this.rows,
    required this.squareSizeMeters,
    required this.originCorner,
    required this.deviceId,
    required this.online,
    required this.lastSeenUtc,
    required this.cutX,
    required this.cutY,
    required this.points,
    required this.simulated,
  });

  final String gridId;
  final String gridName;
  final int columns; // number of X beams
  final int rows; // number of Y beams
  final double squareSizeMeters;
  final String originCorner; // TopLeft, TopRight, BottomLeft, BottomRight
  final String? deviceId; // the ESP32; null = no lasers linked
  final bool online;
  final DateTime? lastSeenUtc;
  final List<int> cutX;
  final List<int> cutY;
  final List<LaserPoint> points;
  final bool simulated;

  factory LaserState.fromJson(Map<String, dynamic> j) => LaserState(
        gridId: j['gridId'] as String,
        gridName: j['gridName'] as String,
        columns: j['columns'] as int,
        rows: j['rows'] as int,
        squareSizeMeters: (j['squareSizeMeters'] as num).toDouble(),
        originCorner: j['originCorner'] as String,
        deviceId: j['deviceId'] as String?,
        online: (j['online'] as bool?) ?? false,
        lastSeenUtc: j['lastSeenUtc'] == null ? null : DateTime.parse(j['lastSeenUtc'] as String),
        cutX: ((j['cutX'] as List?) ?? const []).cast<int>(),
        cutY: ((j['cutY'] as List?) ?? const []).cast<int>(),
        points: [for (final p in (j['points'] as List?) ?? const []) LaserPoint.fromJson(p as Map<String, dynamic>)],
        simulated: (j['simulated'] as bool?) ?? false,
      );

  // "cell (2,1)", "column x2 (no row yet)" or "Clear"
  String get positionText {
    if (points.isNotEmpty) return points.map((p) => 'cell (${p.x},${p.y})').join('  ');
    if (cutX.isNotEmpty) return 'column x${cutX.join(', x')} (no row yet)';
    if (cutY.isNotEmpty) return 'row y${cutY.join(', y')} (no column yet)';
    return 'Clear';
  }
}

// One line of GET /laser-grids/cuts
class LaserCut {
  const LaserCut({required this.id, required this.x, required this.y, required this.cutX, required this.cutY, required this.simulated, required this.atUtc});
  final String id;
  final int? x;
  final int? y;
  final List<int> cutX;
  final List<int> cutY;
  final bool simulated;
  final DateTime atUtc;

  factory LaserCut.fromJson(Map<String, dynamic> j) => LaserCut(
        id: j['id'] as String,
        x: j['x'] as int?,
        y: j['y'] as int?,
        cutX: ((j['cutX'] as List?) ?? const []).cast<int>(),
        cutY: ((j['cutY'] as List?) ?? const []).cast<int>(),
        simulated: (j['simulated'] as bool?) ?? false,
        atUtc: DateTime.parse(j['atUtc'] as String),
      );

  String get beamsText => [...cutX.map((v) => 'x$v'), ...cutY.map((v) => 'y$v')].join(' ');
}

// A drone's live status (the "DroneStatusChanged" message). x and y are CELLS; whole numbers = the middle of a cell.
class DroneLive {
  const DroneLive({
    required this.droneId,
    required this.laserGridId,
    required this.name,
    required this.status,
    required this.x,
    required this.y,
    required this.countX,
    required this.countY,
    required this.lastCrossed,
    required this.targetX,
    required this.targetY,
  });

  final String droneId;
  final String laserGridId;
  final String name;
  final String status; // Idle, Navigating, Arrived, Hovering, Returning
  final double x;
  final double y;
  final int countX; // beams crossed, counted by the drone
  final int countY;
  final String? lastCrossed; // "X1", "Y0"
  final int? targetX;
  final int? targetY;

  factory DroneLive.fromJson(Map<String, dynamic> j) => DroneLive(
        droneId: j['droneId'] as String,
        laserGridId: j['laserGridId'] as String,
        name: j['name'] as String,
        status: j['status'] as String,
        x: (j['x'] as num).toDouble(),
        y: (j['y'] as num).toDouble(),
        countX: j['countX'] as int,
        countY: j['countY'] as int,
        lastCrossed: j['lastCrossed'] as String?,
        targetX: j['targetX'] as int?,
        targetY: j['targetY'] as int?,
      );

  bool get isFlying => status == 'Navigating' || status == 'Returning';

  String get statusText {
    switch (status) {
      case 'Idle':
        return 'At home';
      case 'Navigating':
        return 'Flying to cell ($targetX,$targetY)';
      case 'Arrived':
      case 'Hovering':
        return 'Over cell ($countX,$countY)';
      case 'Returning':
        return 'Returning home';
    }
    return status;
  }
}
