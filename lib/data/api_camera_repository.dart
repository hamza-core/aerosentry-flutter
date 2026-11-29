import '../domain/camera.dart';
import '../domain/errors.dart';
import '../domain/property.dart';
import 'api_errors.dart';
import 'network_layer.dart';
import 'stream_probe.dart';

// DATA - the real server for camera storage. The stream test is still done by the phone itself (StreamProbe).
//
// The server stores host, port and path separately; the app's Camera also has the full address (streamUrl), which we
// rebuild. The server never returns the camera's password (only that one is stored), so cameras loaded from the
// server have password "" in the app.
class ApiCameraRepository implements CameraRepository {
  final _net = NetworkLayer.instance;

  @override
  Future<List<Camera>> cameras(Property property) async {
    final list = await guard(() => _net.get('/cameras/list', query: {'propertyId': property.id})) as List;
    return list.map((e) => _camera(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<StreamTestResult> testStream(Camera camera) => StreamProbe.test(camera);

  @override
  Future<CameraSnapshot> snapshot(Camera camera, Property property) async {
    final picture = await guard(() => _net.getImage('/cameras/get-snapshot', query: {'propertyId': property.id, 'cameraId': camera.id}));
    if (picture.width <= 0 || picture.height <= 0) throw const AppException('The server did not say how big the camera picture is.');
    return CameraSnapshot(jpeg: picture.bytes, width: picture.width, height: picture.height);
  }

  @override
  Future<Camera> save(Camera camera, Property property) async {
    final json = await guard(
      () => _net.send('/cameras/create', 'POST', query: {'propertyId': property.id}, body: _input(camera)),
      conflict: 'A camera with this name already exists. Choose a different name.',
    ) as Map<String, dynamic>;
    return _camera(json).copyWith(password: camera.password, appName: camera.appName);
  }

  // The server REPLACES the whole camera on update. So first read what it has now: a saved password must not be erased
  // by an empty box, and a switched-off camera must not be switched on again.
  @override
  Future<Camera> update(Camera camera, Property property) async {
    final list = await guard(() => _net.get('/cameras/list', query: {'propertyId': property.id})) as List;
    final current = list.cast<Map<String, dynamic>>().where((c) => c['id'] == camera.id).firstOrNull;
    if (current == null) throw const AppException('This camera no longer exists.');
    if (current['hasPassword'] == true && camera.password.isEmpty && camera.username.isNotEmpty) {
      throw const AppException('This camera has a saved password. Type it again to keep it (the server never sends it back). To remove it, clear the username too.');
    }
    final json = await guard(
      () => _net.send('/cameras/update', 'PUT', query: {'propertyId': property.id, 'cameraId': camera.id},
          body: {..._input(camera), 'isActive': current['isActive']}),
      conflict: 'A camera with this name already exists. Choose a different name.',
    ) as Map<String, dynamic>;
    return _camera(json);
  }

  @override
  Future<void> delete(Camera camera, Property property) => guard(
        () => _net.delete('/cameras/delete', query: {'propertyId': property.id, 'cameraId': camera.id}),
        conflict: 'A wall uses this camera. Delete that wall first, then delete the camera.',
      );

  static String _sourceType(CameraSource s) => switch (s) {
        CameraSource.mobileApp => 'MobileApp',
        CameraSource.onvif => 'Onvif',
        CameraSource.rtsp => 'Rtsp',
      };

  // "http://192.168.0.107:8080/video" -> "/video".  "rtsp://host:554/stream1?x=1" -> "/stream1?x=1".  ONVIF has none.
  static String _path(Camera c) {
    if (c.source == CameraSource.onvif) return '';
    final uri = Uri.tryParse(c.streamUrl);
    if (uri == null) return '';
    return uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
  }

  static Map<String, dynamic> _input(Camera c) => {
        'name': c.name,
        'sourceType': _sourceType(c.source),
        'host': c.host,
        'port': c.port,
        'streamPath': _path(c),
        'username': c.username.isEmpty ? null : c.username,
        'password': c.password.isEmpty ? null : c.password,
        'isActive': true,
      };

  static Camera _camera(Map<String, dynamic> j) {
    final host = j['host'] as String;
    final port = j['port'] as int;
    final path = (j['streamPath'] as String?) ?? '';
    final CameraSource source;
    final String streamUrl;
    switch (j['sourceType']) {
      case 'MobileApp':
        source = CameraSource.mobileApp;
        streamUrl = path.toLowerCase().endsWith('.sdp') ? 'rtsp://$host:$port$path' : 'http://$host:$port$path';
      case 'Rtsp':
        source = CameraSource.rtsp;
        streamUrl = 'rtsp://$host:$port$path';
      default:
        source = CameraSource.onvif;
        streamUrl = 'onvif://$host:$port';
    }
    return Camera(
      id: j['id'] as String,
      name: j['name'] as String,
      source: source,
      host: host,
      port: port,
      streamUrl: streamUrl,
      username: (j['username'] as String?) ?? '',
      playbackUrl: (j['playbackUrl'] as String?) ?? '',
    );
  }
}
