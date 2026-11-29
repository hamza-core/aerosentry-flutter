import '../domain/errors.dart';
import '../domain/perimeter.dart';
import '../domain/property.dart';
import 'api_errors.dart';
import 'network_layer.dart';

// DATA - the real server for walls, wall cells and laser grids (a port of APIPerimeterRepository.swift).
//
// The app saves "the whole wall" in one call (rename, cells, grid, routes ...). The server has one call for each part,
// so saveWall first reads the wall as the server has it, then sends ONLY the parts that changed:
//   1. the wall itself (name, annotation, laser grid)   -> walls/create or walls/update
//   2. the cells (labels, lengths, four corners)        -> walls/save-cells
//   3. the laser route of each cell that changed        -> walls/set-cell-route
// Changing the laser grid clears the routes on the server (they belonged to the old grid), as the app expects.
class ApiPerimeterRepository implements PerimeterRepository {
  final _net = NetworkLayer.instance;

  @override
  Future<List<Wall>> walls(Property property) async {
    final list = await guard(() => _net.get('/walls/list', query: {'propertyId': property.id}), conflict: null) as List;
    return list.map((e) => _wall(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<List<LaserGrid>> grids(Property property) async {
    final list = await guard(() => _net.get('/laser-grids/list', query: {'propertyId': property.id})) as List;
    return list.map((e) => _grid(e as Map<String, dynamic>)).toList();
  }

  // A refused grid change (409) carries the server's own words ("used by a wall", "outside the smaller grid").
  @override
  Future<LaserGrid> saveGrid(LaserGrid grid, Property property) async {
    final body = {'name': grid.name, 'rows': grid.rows, 'columns': grid.columns, 'squareSizeMeters': grid.squareSize};
    final json = await guard(() => grid.id.isEmpty
        ? _net.send('/laser-grids/create', 'POST', query: {'propertyId': property.id}, body: body)
        : _net.send('/laser-grids/update', 'PUT', query: {'propertyId': property.id, 'gridId': grid.id}, body: body)) as Map<String, dynamic>;
    return _grid(json);
  }

  @override
  Future<void> deleteGrid(LaserGrid grid, Property property) =>
      guard(() => _net.delete('/laser-grids/delete', query: {'propertyId': property.id, 'gridId': grid.id}));

  @override
  Future<WallCheck> validate(Wall wall, Property property) async {
    final json = await guard(() => _net.get('/walls/validate', query: {'propertyId': property.id, 'wallId': wall.id})) as Map<String, dynamic>;
    return WallCheck(isReady: json['status'] == 'Valid', problems: ((json['problems'] as List?) ?? const []).cast<String>());
  }

  @override
  Future<void> deleteWall(Wall wall, Property property) =>
      guard(() => _net.delete('/walls/delete', query: {'propertyId': property.id, 'wallId': wall.id}));

  @override
  Future<Wall> saveWall(Wall wall, Property property) =>
      guard(() => wall.id.isEmpty ? _create(wall, property) : _update(wall, property), conflict: 'A wall with this name already exists. Choose a different name.');

  // ---- a new wall: the server needs the camera and the annotation from the start
  Future<Wall> _create(Wall wall, Property property) async {
    final cameraId = wall.cameraId;
    final annotation = wall.annotation;
    if (cameraId == null) throw const AppException('Choose a camera for this wall.');
    if (annotation == null || !annotation.isComplete) {
      throw const AppException('Mark the wall on the camera picture first: at least two points on its top edge and two on its bottom edge.');
    }
    final json = await _net.send('/walls/create', 'POST', query: {'propertyId': property.id}, body: _wallBody(wall.name, cameraId, annotation, wall.laserGridId, null, null)) as Map<String, dynamic>;
    if (wall.cells.isEmpty) return _wall(json);
    return _update(wall.copy()..id = json['id'] as String, property);
  }

  // ---- an existing wall: compare with the server, send only what changed
  Future<Wall> _update(Wall wall, Property property) async {
    final q = {'propertyId': property.id, 'wallId': wall.id};
    var current = await _net.get('/walls/get', query: q) as Map<String, dynamic>;

    // 1. the wall itself
    if (wall.cameraId == null) throw const AppException('Choose a camera for this wall.');
    if (wall.cameraId != current['cameraId']) {
      throw const AppException("The wall is marked on its camera's picture, so the camera cannot be changed. Delete the wall and create it again with the other camera.");
    }
    final annotation = wall.annotation ?? _annotation(current);
    final gridChanged = wall.laserGridId != current['laserGridId'];
    final square = wall.cameraSquare;
    final squareChanged = square != _cameraSquare(current);
    if (wall.name != current['name'] || gridChanged || squareChanged || !_sameAnnotation(annotation, _annotation(current))) {
      current = await _net.send('/walls/update', 'PUT', query: q,
          body: _wallBody(wall.name, current['cameraId'] as String, annotation, wall.laserGridId,
              square?.row, square?.column)) as Map<String, dynamic>; // a new grid arrives here with none
    }

    // 2. the cells
    if (!_sameGeometry(wall.cells, (current['cells'] as List).cast<Map<String, dynamic>>())) {
      await _net.command('/walls/save-cells', 'PUT', query: q, body: [for (final c in wall.cells) _cellBody(c)]);
      current = await _net.get('/walls/get', query: q) as Map<String, dynamic>;
    }

    // 3. the laser route of each cell that changed (cells are matched by label)
    final serverCells = (current['cells'] as List).cast<Map<String, dynamic>>();
    for (final cell in wall.cells) {
      final server = serverCells.where((c) => (c['label'] as String).toLowerCase() == cell.label.toLowerCase()).firstOrNull;
      if (server == null) continue;
      final wanted = [for (final s in cell.route) GridSquare(s.row, s.column)];
      final have = [for (final r in (server['route'] as List)) GridSquare((r as Map)['row'] as int, r['col'] as int)];
      if (!_sameRoute(wanted, have)) {
        await _net.command('/walls/set-cell-route', 'PUT',
            query: {...q, 'cellId': server['id'] as String},
            body: [for (final s in wanted) {'row': s.row, 'col': s.column}]);
      }
    }
    return _wall(await _net.get('/walls/get', query: q) as Map<String, dynamic>);
  }

  // ---- converting between the app's models and the server's JSON

  static List<double> _xy(NormalizedPoint p) => [p.x, p.y];
  static NormalizedPoint _point(dynamic xy) => NormalizedPoint((xy[0] as num).toDouble(), (xy[1] as num).toDouble());

  static Map<String, dynamic> _wallBody(String name, String cameraId, WallAnnotation a, String? gridId, int? row, int? col) => {
        'name': name,
        'cameraId': cameraId,
        'frameWidth': a.frameWidth,
        'frameHeight': a.frameHeight,
        'wallTopPoints': a.top.map(_xy).toList(),
        'wallBottomPoints': a.bottom.map(_xy).toList(),
        'laserGridId': gridId,
        'cameraGridRow': row,
        'cameraGridCol': col,
      };

  // The app's corner order is top left, bottom left, top right, bottom right.
  static Map<String, dynamic> _cellBody(WallCell c) => {
        'label': c.label,
        'lengthMeters': c.lengthMeters,
        'topLeft': _xy(c.corners[0]),
        'bottomLeft': _xy(c.corners[1]),
        'topRight': _xy(c.corners[2]),
        'bottomRight': _xy(c.corners[3]),
      };

  static WallAnnotation _annotation(Map<String, dynamic> j) => WallAnnotation(
        top: (j['wallTopPoints'] as List).map(_point).toList(),
        bottom: (j['wallBottomPoints'] as List).map(_point).toList(),
        frameWidth: j['frameWidth'] as int,
        frameHeight: j['frameHeight'] as int,
      );

  static bool _sameAnnotation(WallAnnotation a, WallAnnotation b) =>
      a.frameWidth == b.frameWidth && a.frameHeight == b.frameHeight && _samePoints(a.top, b.top) && _samePoints(a.bottom, b.bottom);

  static bool _samePoints(List<NormalizedPoint> a, List<NormalizedPoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameRoute(List<GridSquare> a, List<GridSquare> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // Same cells in the same order, with the same length and the same four corners?
  static bool _sameGeometry(List<WallCell> cells, List<Map<String, dynamic>> server) {
    final sorted = [...server]..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));
    if (cells.length != sorted.length) return false;
    for (var i = 0; i < cells.length; i++) {
      final app = cells[i];
      final remote = sorted[i];
      if (app.label != remote['label'] || ((app.lengthMeters) - (remote['lengthMeters'] as num).toDouble()).abs() > 1e-9 || app.corners.length != 4) return false;
      final corners = [remote['topLeft'], remote['bottomLeft'], remote['topRight'], remote['bottomRight']].map(_point).toList();
      if (!_samePoints(app.corners, corners)) return false;
    }
    return true;
  }

  static GridSquare? _cameraSquare(Map<String, dynamic> j) {
    final row = j['cameraGridRow'] as int?;
    final column = j['cameraGridCol'] as int?;
    return row == null || column == null ? null : GridSquare(row, column);
  }

  static Wall _wall(Map<String, dynamic> j) {
    final cells = ((j['cells'] as List).cast<Map<String, dynamic>>()..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int))).map((c) => WallCell(
          id: c['id'] as String,
          label: c['label'] as String,
          lengthMeters: (c['lengthMeters'] as num).toDouble(),
          corners: [c['topLeft'], c['bottomLeft'], c['topRight'], c['bottomRight']].map(_point).toList(),
          route: [for (final r in (c['route'] as List)) GridSquare((r as Map)['row'] as int, r['col'] as int)],
        )).toList();
    return Wall(
      id: j['id'] as String,
      name: j['name'] as String,
      cameraId: j['cameraId'] as String?,
      cells: cells,
      laserGridId: j['laserGridId'] as String?,
      annotation: _annotation(j),
      detectionEnabled: (j['detectionEnabled'] as bool?) ?? false,
      cameraSquare: _cameraSquare(j),
    );
  }

  static LaserGrid _grid(Map<String, dynamic> j) => LaserGrid(
        id: j['id'] as String,
        name: j['name'] as String,
        columns: j['columns'] as int,
        rows: j['rows'] as int,
        squareSize: (j['squareSizeMeters'] as num).toDouble(),
      );
}
