import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme.dart';
import '../../domain/camera.dart';

// How a screen shows a camera's live picture without knowing which kind of stream it is.
//
// A phone camera app (IP Webcam) can serve only ONE kind of stream at a time: while the media server holds its H.264 /
// RTSP connection (/h264.sdp, which the intrusion-detection worker needs), the phone's MJPEG /video stops delivering
// pictures, and the other way round. So:
//   - a camera saved with an RTSP path (/h264.sdp) is played from the media server (HLS, `playbackUrl`). The media
//     server keeps ONE connection to the phone and serves every screen and the worker from it;
//   - a camera saved with /video is played directly (MJPEG, low delay);
//   - other cameras use the media server's address when there is one.
class LiveVideo extends StatelessWidget {
  const LiveVideo({super.key, required this.camera});
  final Camera camera;

  @override
  Widget build(BuildContext context) {
    final hls = camera.playbackUrl.isNotEmpty && (camera.usesRtspPath || camera.source != CameraSource.mobileApp);
    if (hls) return _HlsView(url: camera.playbackUrl);
    final uri = Uri.tryParse(camera.streamUrl);
    if (camera.source == CameraSource.mobileApp && uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      return _MjpegView(uri: uri, username: camera.username, password: camera.password);
    }
    return const _Message('Live video for this camera is not available.');
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.busy = false});
  final String text;
  final bool busy;

  @override
  Widget build(BuildContext context) => Container(
        color: context.colors.videoBase,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (busy) const Padding(padding: EdgeInsets.only(bottom: 10), child: CircularProgressIndicator(color: Colors.white54)),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
        ]),
      );
}

// ---- HLS from the media server (video_player uses the phone's own player)
class _HlsView extends StatefulWidget {
  const _HlsView({required this.url});
  final String url;

  @override
  State<_HlsView> createState() => _HlsViewState();
}

class _HlsViewState extends State<_HlsView> {
  VideoPlayerController? _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final controller = VideoPlayerController.networkUrl(Uri.parse(widget.url), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    _controller = controller;
    try {
      await controller.initialize().timeout(const Duration(seconds: 30)); // the media server starts the camera on demand
      await controller.setVolume(0);
      await controller.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'The stream did not start. Is the media server running, and is the camera on?');
      // Try again after a few seconds while this view is still on screen.
      Future<void>.delayed(const Duration(seconds: 5), () {
        if (mounted && _error != null) {
          controller.dispose();
          setState(() { _controller = null; _error = null; });
          _start();
        }
      });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    if (_error != null) return _Message(_error!);
    if (c == null || !c.value.isInitialized) return const _Message('Connecting to the camera...', busy: true);
    return FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c)));
  }
}

// ---- MJPEG straight from the phone camera: a never-ending HTTP reply of JPEG pictures, one after the other
class _MjpegView extends StatefulWidget {
  const _MjpegView({required this.uri, required this.username, required this.password});
  final Uri uri;
  final String username;
  final String password;

  @override
  State<_MjpegView> createState() => _MjpegViewState();
}

class _MjpegViewState extends State<_MjpegView> {
  Uint8List? _frame;
  String? _error;
  HttpClient? _client;
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _stopped = true;
    _client?.close(force: true);
    super.dispose();
  }

  Future<void> _run() async {
    while (!_stopped) {
      try {
        _client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
        final request = await _client!.getUrl(widget.uri);
        if (widget.username.isNotEmpty) {
          request.headers.set('Authorization', 'Basic ${base64.encode(utf8.encode('${widget.username}:${widget.password}'))}');
        }
        final response = await request.close();
        if (response.statusCode != 200) throw const HttpException('refused');
        final bytes = <int>[];
        await for (final chunk in response) {
          if (_stopped) return;
          bytes.addAll(chunk);
          // cut out every complete picture (starts with FF D8, ends with FF D9) and show the newest one
          Uint8List? newest;
          while (true) {
            final start = _find(bytes, 0xD8, 0);
            if (start < 0) {
              if (bytes.length > 2) bytes.removeRange(0, bytes.length - 2);
              break;
            }
            final end = _find(bytes, 0xD9, start + 2);
            if (end < 0) {
              bytes.removeRange(0, start);
              break;
            }
            newest = Uint8List.fromList(bytes.sublist(start, end + 2));
            bytes.removeRange(0, end + 2);
          }
          if (newest != null && mounted) setState(() { _frame = newest; _error = null; });
          if (bytes.length > 4 * 1024 * 1024) bytes.clear();
        }
      } catch (_) {
        if (mounted && _frame == null) setState(() => _error = 'No picture from ${widget.uri.host}. Is the camera on, and is nothing else using it?');
      }
      if (_stopped) return;
      await Future<void>.delayed(const Duration(seconds: 3)); // then try again
    }
  }

  // The position of the byte pair FF <second>, or -1.
  static int _find(List<int> b, int second, int from) {
    for (var i = from; i + 1 < b.length; i++) {
      if (b[i] == 0xFF && b[i + 1] == second) return i;
    }
    return -1;
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    if (frame == null) return _Message(_error ?? 'Connecting to the camera...', busy: _error == null);
    return Image.memory(frame, fit: BoxFit.cover, gaplessPlayback: true, width: double.infinity, height: double.infinity);
  }
}
