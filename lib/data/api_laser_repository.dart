import '../domain/laser.dart';
import '../domain/property.dart';
import 'api_errors.dart';
import 'network_layer.dart';

// DATA - the live laser grid and the drones' live position (the same calls as the web app).
//   GET  /laser-grids/live       what the beams show right now
//   GET  /laser-grids/cuts       the last cuts
//   POST /laser-grids/simulate   admins: pretend beams are cut, to test without the lasers ([] and [] = all clear)
//   GET  /drones/list            the drones, each with its live status
// After the first load the server PUSHES changes (AlertLive.laserStates / droneStatuses).
class ApiLaserRepository {
  final _net = NetworkLayer.instance;

  Future<LaserState> live(Property property, String gridId) async {
    final json = await guard(() => _net.get('/laser-grids/live', query: {'propertyId': property.id, 'gridId': gridId}));
    return LaserState.fromJson(json as Map<String, dynamic>);
  }

  Future<List<LaserCut>> cuts(Property property, String gridId, {int take = 30}) async {
    final list = await guard(() => _net.get('/laser-grids/cuts', query: {'propertyId': property.id, 'gridId': gridId, 'take': '$take'}));
    return [for (final c in list as List) LaserCut.fromJson(c as Map<String, dynamic>)];
  }

  Future<LaserState> simulate(Property property, String gridId, List<int> cutX, List<int> cutY) async {
    final json = await guard(() => _net.send('/laser-grids/simulate', 'POST',
        query: {'propertyId': property.id, 'gridId': gridId}, body: {'cutX': cutX, 'cutY': cutY}));
    return LaserState.fromJson(json as Map<String, dynamic>);
  }

  Future<List<DroneLive>> drones(Property property) async {
    final list = await guard(() => _net.get('/drones/list', query: {'propertyId': property.id}));
    return [for (final d in list as List) DroneLive.fromJson((d as Map<String, dynamic>)['status'] as Map<String, dynamic>)];
  }
}
