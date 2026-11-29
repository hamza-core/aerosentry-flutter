import 'errors.dart';
import 'property.dart';

// DOMAIN - cameras.

enum CameraSource {
  mobileApp('Mobile camera'), // a phone streaming over Wi-Fi (IP Webcam app)
  onvif('CCTV / NVR'), // CCTV / NVR found through ONVIF
  rtsp('CCTV / NVR'); // CCTV / NVR with a direct RTSP address

  const CameraSource(this.title);
  final String title;
}

class Camera {
  const Camera({
    required this.id,
    required this.name,
    required this.source,
    required this.host,
    required this.port,
    required this.streamUrl,
    this.username = '',
    this.password = '',
    this.appName,
    this.playbackUrl = '',
  });

  final String id;
  final String name;
  final CameraSource source;
  final String host;
  final int port;
  final String streamUrl; // full address of the video stream
  final String username;
  final String password;
  final String? appName;
  final String playbackUrl; // HLS address from the media server

  String get address => '$host:$port';
  String get subtitle => '${source.title} · $host';

  // A phone camera saved with an RTSP path such as "/h264.sdp" (not the HTTP picture stream "/video").
  bool get usesRtspPath => source == CameraSource.mobileApp && streamUrl.toLowerCase().endsWith('.sdp');

  Camera copyWith({String? password, String? appName}) => Camera(
        id: id, name: name, source: source, host: host, port: port, streamUrl: streamUrl,
        username: username, password: password ?? this.password, appName: appName ?? this.appName, playbackUrl: playbackUrl,
      );
}

// The phone apps that can stream video over Wi-Fi. Picking one pre-fills the port and path it normally uses.
enum MobileCameraApp {
  ipWebcam('IP Webcam', 8080, 'Open IP Webcam, tap Start server, and copy the IPv4 address and port shown on the screen.'),
  droidCam('DroidCam', 4747, 'Open DroidCam on the phone and copy the Wi-Fi IP and DroidCam Port shown on its screen.'),
  ipCameraLite('IP Camera Lite', 8081, 'Open IP Camera Lite, start streaming, and copy the address shown on the screen.'),
  other('Other app', 8080, 'Enter the address and stream path of any app that streams video over Wi-Fi.');

  const MobileCameraApp(this.title, this.defaultPort, this.hint);
  final String title;
  final int defaultPort;
  final String hint;
  String get defaultPath => '/video';
}

// What the user typed on the form. Everything is text; CameraService checks it.
class CameraForm {
  CameraSource source = CameraSource.mobileApp;
  MobileCameraApp app = MobileCameraApp.ipWebcam;
  String name = '';
  String ipAddress = '';
  String port = '';
  String streamPath = '/video';
  String rtspUrl = '';
  String username = '';
  String password = '';
}

// One still picture from a camera. width and height are its size in pixels: the wall annotation is stored as
// fractions of exactly this picture, so the size must be the real one.
class CameraSnapshot {
  const CameraSnapshot({required this.jpeg, required this.width, required this.height});
  final List<int> jpeg;
  final int width;
  final int height;
}

class StreamTestResult {
  const StreamTestResult({required this.resolution, required this.latencyMs});
  final String resolution;
  final int latencyMs;
}

abstract class CameraRepository {
  Future<List<Camera>> cameras(Property property);
  Future<StreamTestResult> testStream(Camera camera);
  Future<Camera> save(Camera camera, Property property);
  Future<Camera> update(Camera camera, Property property);
  Future<void> delete(Camera camera, Property property);
  Future<CameraSnapshot> snapshot(Camera camera, Property property);
}

class CameraService {
  CameraService(this._repository);
  final CameraRepository _repository;

  Future<List<Camera>> cameras(Property property) => _repository.cameras(property);

  // Checks the form, rejects a duplicate name, and returns a camera ready to be tested.
  Future<Camera> prepare(CameraForm form, Property property) async {
    final name = form.name.trim();
    if (name.isEmpty) throw const AppException('Enter a camera name.');
    final camera = _makeCamera(form, name);
    final existing = await _repository.cameras(property);
    if (existing.any((c) => c.name.toLowerCase() == name.toLowerCase())) {
      throw const AppException('A camera with this name already exists. Choose a different name.');
    }
    return camera;
  }

  Future<StreamTestResult> testStream(Camera camera) => _repository.testStream(camera);
  Future<Camera> save(Camera camera, Property property) => _repository.save(camera, property);

  // The edit form, filled in with what the camera has now. The password is never filled in.
  CameraForm formFor(Camera camera) {
    final form = CameraForm()
      ..source = camera.source
      ..name = camera.name
      ..ipAddress = camera.host
      ..port = '${camera.port}'
      ..username = camera.username;
    if (camera.source == CameraSource.mobileApp) {
      final uri = Uri.tryParse(camera.streamUrl);
      if (uri != null) form.streamPath = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
    } else if (camera.source == CameraSource.rtsp) {
      form.rtspUrl = camera.streamUrl;
    }
    return form;
  }

  // Saves the changes to an existing camera. The kind of camera (phone, ONVIF, RTSP) stays the same. A saved password
  // is never sent to the app, so ONVIF (which needs one) must have it typed again; the repository checks the others.
  Future<Camera> update(Camera original, CameraForm form, Property property) async {
    final name = form.name.trim();
    if (name.isEmpty) throw const AppException('Enter a camera name.');
    final made = _makeCamera(form, name);
    final changed = Camera(
      id: original.id, name: made.name, source: made.source, host: made.host, port: made.port, streamUrl: made.streamUrl,
      username: made.username, password: made.password,
    );
    final existing = await _repository.cameras(property);
    if (existing.any((c) => c.id != original.id && c.name.toLowerCase() == name.toLowerCase())) {
      throw const AppException('A camera with this name already exists. Choose a different name.');
    }
    return _repository.update(changed, property);
  }

  Future<void> delete(Camera camera, Property property) => _repository.delete(camera, property);

  // A still picture to draw the wall annotation on.
  Future<CameraSnapshot> snapshot(Camera camera, Property property) => _repository.snapshot(camera, property);

  Camera _makeCamera(CameraForm form, String name) {
    final username = form.username.trim();
    final password = form.password;
    switch (form.source) {
      case CameraSource.mobileApp:
        final host = _checkIp(form.ipAddress);
        final port = _checkPort(form.port);
        var path = form.streamPath.trim();
        if (!path.startsWith('/')) path = '/$path';
        // An RTSP path (/h264.sdp) is read through the media server over RTSP, not HTTP.
        final scheme = path.toLowerCase().endsWith('.sdp') ? 'rtsp' : 'http';
        return Camera(
          id: '', name: name, source: CameraSource.mobileApp, host: host, port: port,
          streamUrl: '$scheme://$host:$port$path', username: username, password: password, appName: form.app.title,
        );
      case CameraSource.onvif:
        final host = _checkIp(form.ipAddress);
        final port = _checkPort(form.port);
        if (username.isEmpty || password.isEmpty) throw const AppException('ONVIF cameras need a username and password.');
        return Camera(id: '', name: name, source: CameraSource.onvif, host: host, port: port,
            streamUrl: 'onvif://$host:$port', username: username, password: password);
      case CameraSource.rtsp:
        final text = form.rtspUrl.trim();
        final uri = Uri.tryParse(text);
        if (!text.toLowerCase().startsWith('rtsp://') || uri == null || uri.host.isEmpty) {
          throw const AppException('Enter a full RTSP address, for example rtsp://192.168.1.20:554/stream1.');
        }
        return Camera(id: '', name: name, source: CameraSource.rtsp, host: uri.host, port: uri.hasPort ? uri.port : 554,
            streamUrl: text, username: username, password: password);
    }
  }

  String _checkIp(String text) {
    final value = text.trim();
    final parts = value.split('.');
    final valid = parts.length == 4 && parts.every((p) {
      final n = int.tryParse(p);
      return n != null && n >= 0 && n <= 255;
    });
    if (!valid) throw const AppException('Enter a valid IP address, for example 192.168.1.50.');
    return value;
  }

  int _checkPort(String text) {
    final port = int.tryParse(text.trim());
    if (port == null || port < 1 || port > 65535) throw const AppException('Port must be a number from 1 to 65535.');
    return port;
  }
}
