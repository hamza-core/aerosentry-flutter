import 'errors.dart';
import 'property.dart';

// DOMAIN - walls, wall cells, the wall annotation and laser grids (a port of Perimeter.swift).

// A point on the camera picture. x and y go from 0 to 1 (0,0 = top left), so it works for any picture size.
class NormalizedPoint {
  const NormalizedPoint(this.x, this.y);
  final double x;
  final double y;

  @override
  bool operator ==(Object other) => other is NormalizedPoint && (other.x - x).abs() < 1e-9 && (other.y - y).abs() < 1e-9;
  @override
  int get hashCode => Object.hash(x.toStringAsFixed(9), y.toStringAsFixed(9));
}

// One laser square. Row 0 is nearest the wall.
class GridSquare {
  const GridSquare(this.row, this.column);
  final int row;
  final int column;
  String get label => '$row,$column';

  @override
  bool operator ==(Object other) => other is GridSquare && other.row == row && other.column == column;
  @override
  int get hashCode => Object.hash(row, column);
}

// The four corners of a cell are tapped in this order.
enum CellCorner {
  topLeft('Top left', 'TL'),
  bottomLeft('Bottom left', 'BL'),
  topRight('Top right', 'TR'),
  bottomRight('Bottom right', 'BR');

  const CellCorner(this.title, this.short);
  final String title;
  final String short;
}

// A marked section of the wall, e.g. "A1" covering 10 m.
class WallCell {
  WallCell({required this.id, required this.label, this.lengthMeters = 10, List<NormalizedPoint>? corners, List<GridSquare>? route})
      : corners = corners ?? [],
        route = route ?? [];

  String id;
  String label;
  double lengthMeters;
  List<NormalizedPoint> corners; // in CellCorner order, up to 4
  List<GridSquare> route; // laser squares in the order the drone visits them

  bool get isMarked => corners.length == CellCorner.values.length;
  bool get isLinked => route.isNotEmpty;

  WallCell copy() => WallCell(id: id, label: label, lengthMeters: lengthMeters, corners: [...corners], route: [...route]);
}

// The wall annotation: where the wall is on the camera picture. A line through 2 to 100 points along its TOP edge and
// one along its BOTTOM edge. The intrusion model works from exactly these lines.
class WallAnnotation {
  const WallAnnotation({this.top = const [], this.bottom = const [], this.frameWidth = 0, this.frameHeight = 0});
  static const minEdgePoints = 2;
  static const maxEdgePoints = 100; // the server's limits
  static bool isValidEdge(List<NormalizedPoint> edge) => edge.length >= minEdgePoints && edge.length <= maxEdgePoints;

  final List<NormalizedPoint> top;
  final List<NormalizedPoint> bottom;
  final int frameWidth; // size in pixels of the picture it was drawn on
  final int frameHeight;

  bool get isComplete => isValidEdge(top) && isValidEdge(bottom) && frameWidth > 0 && frameHeight > 0;
}

class Wall {
  Wall({required this.id, required this.name, this.cameraId, List<WallCell>? cells, this.laserGridId, this.annotation, this.detectionEnabled = false, this.cameraSquare})
      : cells = cells ?? [];

  String id;
  String name;
  String? cameraId;
  List<WallCell> cells;
  String? laserGridId;
  WallAnnotation? annotation;
  bool detectionEnabled; // the wall is being watched
  GridSquare? cameraSquare; // where this wall's camera stands on the laser grid

  double get totalLength => cells.fold(0, (sum, c) => sum + c.lengthMeters);
  bool get isAnnotated => annotation?.isComplete ?? false;
  bool get isMarked => cells.isNotEmpty && cells.every((c) => c.isMarked);
  // Every cell has a laser route.
  bool get areCellsLinked => laserGridId != null && cells.isNotEmpty && cells.every((c) => c.isLinked);
  // The same rule as the web app and the server: all cells linked AND the camera's position set.
  bool get isMapped => areCellsLinked && cameraSquare != null;

  Wall copy() => Wall(
      id: id, name: name, cameraId: cameraId, cells: [for (final c in cells) c.copy()], laserGridId: laserGridId,
      annotation: annotation, detectionEnabled: detectionEnabled, cameraSquare: cameraSquare);

  // Where a cell starts and ends along the wall, in metres: "0-10 m"
  String rangeText(WallCell cell) {
    var start = 0.0;
    for (final other in cells) {
      if (other.id == cell.id) return '${meters(start)}-${meters(start + other.lengthMeters)} m';
      start += other.lengthMeters;
    }
    return '0-0 m';
  }

  String get statusText {
    if (cells.isEmpty) return 'No cells';
    if (!isMarked) return 'Not marked';
    if (laserGridId == null) return 'No grid';
    if (!areCellsLinked) return 'Unlinked';
    return isMapped ? 'Mapped' : 'No camera position';
  }
}

class LaserGrid {
  const LaserGrid({required this.id, required this.name, required this.columns, required this.rows, required this.squareSize});
  final String id;
  final String name;
  final int columns;
  final int rows;
  final double squareSize; // metres

  int get totalSquares => columns * rows;
  String get sizeText => '$columns × $rows · ${meters(squareSize)} m squares';
}

// 10.0 -> "10", 3.5 -> "3.5"
String meters(double v) => v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);

// The server's answer to "is this wall ready?"
class WallCheck {
  const WallCheck({required this.isReady, required this.problems});
  final bool isReady;
  final List<String> problems;
}

abstract class PerimeterRepository {
  Future<WallCheck> validate(Wall wall, Property property);
  Future<void> deleteGrid(LaserGrid grid, Property property);
  Future<List<Wall>> walls(Property property);
  Future<List<LaserGrid>> grids(Property property);
  Future<Wall> saveWall(Wall wall, Property property); // empty id = new wall
  Future<void> deleteWall(Wall wall, Property property);
  Future<LaserGrid> saveGrid(LaserGrid grid, Property property); // empty id = new grid
}

class PerimeterService {
  PerimeterService(this._repository);
  final PerimeterRepository _repository;

  Future<List<Wall>> walls(Property property) => _repository.walls(property);
  Future<List<LaserGrid>> grids(Property property) => _repository.grids(property);

  // ---- walls

  Future<Wall> createWall(String name, String? cameraId, WallAnnotation? annotation, Property property) async {
    name = name.trim();
    if (name.isEmpty) throw const AppException('Enter a wall name.');
    if (cameraId == null) throw const AppException('Choose a camera for this wall.');
    if (annotation == null || !annotation.isComplete) {
      throw const AppException('Mark the wall on the camera picture first: at least two points on its top edge and two on its bottom edge.');
    }
    final existing = await _repository.walls(property);
    if (existing.any((w) => w.name.toLowerCase() == name.toLowerCase())) {
      throw const AppException('A wall with this name already exists. Choose a different name.');
    }
    return _repository.saveWall(Wall(id: '', name: name, cameraId: cameraId, annotation: annotation), property);
  }

  Future<Wall> rename(Wall wall, String name, Property property) async {
    name = name.trim();
    if (name.isEmpty) throw const AppException('Enter a wall name.');
    final existing = await _repository.walls(property);
    if (existing.any((w) => w.id != wall.id && w.name.toLowerCase() == name.toLowerCase())) {
      throw const AppException('A wall with this name already exists. Choose a different name.');
    }
    return _repository.saveWall(wall.copy()..name = name, property);
  }

  // Draws the wall again on a camera picture (replaces the old annotation).
  Future<Wall> saveAnnotation(WallAnnotation annotation, Wall wall, Property property) {
    if (!annotation.isComplete) {
      throw const AppException('Mark the wall on the camera picture first: at least two points on its top edge and two on its bottom edge.');
    }
    return _repository.saveWall(wall.copy()..annotation = annotation, property);
  }

  Future<void> deleteWall(Wall wall, Property property) => _repository.deleteWall(wall, property);

  // Saves the marked cells (every cell needs a length and all four corners).
  Future<Wall> saveCells(List<WallCell> cells, Wall wall, Property property) {
    if (cells.isEmpty) throw const AppException('Add at least one cell.');
    for (final c in cells) {
      if (c.lengthMeters <= 0) throw const AppException('Each cell needs a length greater than 0 m.');
      if (!c.isMarked) throw AppException('Mark all four corners of ${c.label} on the image.');
    }
    return _repository.saveWall(wall.copy()..cells = [for (final c in cells) c.copy()], property);
  }

  // ---- laser grids

  Future<LaserGrid> createGrid(String name, String columns, String rows, String squareSize, Property property) =>
      _saveGrid('', name, columns, rows, squareSize, property);

  // The server refuses a smaller grid that would leave a linked square or a camera position outside it.
  Future<LaserGrid> updateGrid(LaserGrid grid, String name, String columns, String rows, String squareSize, Property property) =>
      _saveGrid(grid.id, name, columns, rows, squareSize, property);

  // The server refuses to delete a grid that a wall uses.
  Future<void> deleteGrid(LaserGrid grid, Property property) => _repository.deleteGrid(grid, property);

  Future<WallCheck> check(Wall wall, Property property) => _repository.validate(wall, property);

  Future<LaserGrid> _saveGrid(String id, String name, String columns, String rows, String squareSize, Property property) async {
    name = name.trim();
    if (name.isEmpty) throw const AppException('Enter a name for the laser grid.');
    final c = int.tryParse(columns.trim());
    final r = int.tryParse(rows.trim());
    final size = double.tryParse(squareSize.trim().replaceAll(',', '.'));
    if (c == null || c < 1 || c > 50 || r == null || r < 1 || r > 50 || size == null || size < 0.1 || size > 100) {
      throw const AppException('Columns and rows must be from 1 to 50, and the square size from 0.1 to 100 metres.');
    }
    final existing = await _repository.grids(property);
    if (existing.any((g) => g.id != id && g.name.toLowerCase() == name.toLowerCase())) {
      throw const AppException('A laser grid with this name already exists.');
    }
    return _repository.saveGrid(LaserGrid(id: id, name: name, columns: c, rows: r, squareSize: size), property);
  }

  Future<Wall> assignGrid(String gridId, Wall wall, Property property) {
    final updated = wall.copy();
    // A different grid means the old squares no longer apply.
    if (updated.laserGridId != gridId) {
      for (final c in updated.cells) {
        c.route = [];
      }
      updated.cameraSquare = null;
    }
    updated.laserGridId = gridId;
    return _repository.saveWall(updated, property);
  }

  // Where the camera stands, as a square of the wall's laser grid.
  Future<Wall> setCameraSquare(GridSquare square, Wall wall, Property property) {
    if (wall.laserGridId == null) throw const AppException('Choose a laser grid for this wall first.');
    return _repository.saveWall(wall.copy()..cameraSquare = square, property);
  }

  // ---- links

  // Squares of the same grid that other cells (on any wall) already use: square -> the cell that has it.
  Map<GridSquare, String> squaresInUse(String gridId, String exceptCellId, List<Wall> walls, {String? thisWallId}) {
    final used = <GridSquare, String>{};
    for (final w in walls.where((w) => w.laserGridId == gridId)) {
      for (final c in w.cells.where((c) => c.id != exceptCellId)) {
        for (final s in c.route) {
          used[s] = w.id == thisWallId ? c.label : '•';
        }
      }
    }
    return used;
  }

  Future<Wall> saveRoute(List<GridSquare> route, String cellId, Wall wall, List<Wall> allWalls, Property property) {
    if (route.isEmpty) throw const AppException('Tap at least one laser square.');
    final gridId = wall.laserGridId;
    if (gridId == null) throw const AppException('Tap at least one laser square.');
    final used = squaresInUse(gridId, cellId, allWalls);
    if (route.any(used.containsKey)) throw const AppException('One of these squares is already linked to another cell.');
    final updated = wall.copy();
    updated.cells.firstWhere((c) => c.id == cellId).route = [...route];
    return _repository.saveWall(updated, property);
  }

  Future<Wall> clearRoute(String cellId, Wall wall, Property property) {
    final updated = wall.copy();
    updated.cells.firstWhere((c) => c.id == cellId).route = [];
    return _repository.saveWall(updated, property);
  }
}
