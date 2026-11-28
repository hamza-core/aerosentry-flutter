import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../domain/camera.dart';
import '../domain/errors.dart';

// DATA - really tests a camera connection from the phone (used by "Test Stream").
//  - HTTP picture streams (phone apps, /video): waits for the first picture and reads its size and delay.
//  - RTSP paths (/h264.sdp), RTSP and ONVIF cameras: checks that the device accepts a connection on its port.
class StreamProbe {
  static Future<StreamTestResult> test(Camera camera) async {
    final unreachable = AppException('The app could not reach ${camera.address}. Check that the camera is on and on the same network.');
    try {
      final uri = Uri.tryParse(camera.streamUrl);
      final isHttp = uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
      if (!camera.usesRtspPath && isHttp) return await _probeHttp(camera, uri).timeout(const Duration(seconds: 8));
      return await _probePort(camera).timeout(const Duration(seconds: 8));
    } on TimeoutException {
      throw unreachable;
    } on SocketException {
      throw unreachable;
    } on HttpException {
      throw unreachable;
    }
  }

  static Future<StreamTestResult> _probeHttp(Camera camera, Uri uri) async {
    final started = DateTime.now();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.getUrl(uri);
      if (camera.username.isNotEmpty) {
        request.headers.set('Authorization', 'Basic ${base64.encode(utf8.encode('${camera.username}:${camera.password}'))}');
      }
      final response = await request.close();
      if (response.statusCode != 200) throw const HttpException('not ok');
      final bytes = BytesBuilder();
      await for (final chunk in response) {
        bytes.add(chunk);
        final size = jpegSize(bytes.toBytes());
        if (size != null) {
          return StreamTestResult(
            resolution: '${size.$1} × ${size.$2}',
            latencyMs: DateTime.now().difference(started).inMilliseconds,
          );
        }
        if (bytes.length > 4 * 1024 * 1024) break;
      }
      throw const HttpException('no picture');
    } finally {
      client.close(force: true);
    }
  }

  static Future<StreamTestResult> _probePort(Camera camera) async {
    final started = DateTime.now();
    final socket = await Socket.connect(camera.host, camera.port, timeout: const Duration(seconds: 5));
    socket.destroy();
    return StreamTestResult(resolution: 'Device reachable', latencyMs: DateTime.now().difference(started).inMilliseconds);
  }

  // The size of the first JPEG picture in these bytes: scan the markers until a "start of frame".
  static (int, int)? jpegSize(Uint8List b) {
    if (b.length < 4) return null;
    var i = 0;
    while (i + 3 < b.length && !(b[i] == 0xFF && b[i + 1] == 0xD8)) {
      i++;
    }
    i += 2;
    while (i + 9 < b.length) {
      if (b[i] != 0xFF) {
        i++;
        continue;
      }
      final marker = b[i + 1];
      if (marker == 0xD8 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
        i += 2;
        continue;
      }
      final length = (b[i + 2] << 8) | b[i + 3];
      final isFrame = marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC;
      if (isFrame) {
        final height = (b[i + 5] << 8) | b[i + 6];
        final width = (b[i + 7] << 8) | b[i + 8];
        return (width, height);
      }
      i += 2 + length;
    }
    return null;
  }
}
