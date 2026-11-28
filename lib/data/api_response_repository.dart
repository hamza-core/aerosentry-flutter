import '../domain/perimeter.dart';
import '../domain/property.dart';
import '../domain/setup.dart';
import 'api_errors.dart';
import 'network_layer.dart';

// DATA - "automatic response" on the real server. With no drone yet, ACTIVATING it means the system starts WATCHING:
// detection/start on every wall of the property. DEACTIVATING stops it. The ingest worker must be running to send
// the camera pictures. thresholdPercent is how sure the model must be (0 to 100).
class ApiResponseRepository implements ResponseRepository {
  final _net = NetworkLayer.instance;

  @override
  Future<void> setWatching(bool on, int thresholdPercent, Property property) => guard(() async {
        final list = await _net.get('/walls/list', query: {'propertyId': property.id}) as List;
        for (final w in list.cast<Map<String, dynamic>>()) {
          final q = {'propertyId': property.id, 'wallId': w['id'] as String};
          if (on) {
            await _net.command('/detection/start', 'POST', query: {...q, 'threshold': (thresholdPercent / 100).toStringAsFixed(2)});
          } else if (w['detectionEnabled'] == true) {
            await _net.command('/detection/stop', 'POST', query: q);
          }
        }
      });
}

// Re-exported so a screen needs one import for the whole perimeter picture.
typedef WallList = List<Wall>;
