// DATA - where the media server's video is, as seen from THIS device.
//
// The backend says where to watch a camera (playbackUrl, for example http://localhost:8888/cam-<id>/index.m3u8).
// "localhost" there means the computer the backend runs on. On a phone or the Android emulator it would mean the phone
// itself, so it is replaced by the address the app uses to reach the backend.
class MediaServerAddress {
  static const webRtcPort = int.fromEnvironment('WEBRTC_PORT', defaultValue: 8889);

  static Uri? reachable(String address, String serverUrl) {
    final uri = Uri.tryParse(address);
    if (uri == null || uri.host.isEmpty) return null;
    final server = Uri.tryParse(serverUrl)?.host ?? '';
    final isLocal = const ['localhost', '127.0.0.1', '::1'].contains(uri.host.toLowerCase());
    return isLocal && server.isNotEmpty ? uri.replace(host: server) : uri;
  }

  // The low-delay (WebRTC, "WHEP") address of the same camera: http://<host>:8889/cam-<id>/whep
  static Uri? lowDelay(String playbackUrl, String serverUrl, {int port = webRtcPort}) {
    final playback = reachable(playbackUrl, serverUrl);
    if (playback == null || playback.pathSegments.isEmpty || playback.pathSegments.first.isEmpty) return null;
    return Uri(scheme: 'http', host: playback.host, port: port, path: '/${playback.pathSegments.first}/whep');
  }
}
