import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

// The liveness video. The person presses Start, a 3-2-1 countdown runs, then the front camera records for about
// 16 seconds while the screen shows (and the phone SAYS) what to do: look straight, turn left, turn right, tilt up,
// tilt down. There is no checking on the phone: the whole video goes to the server, which looks at the frames, picks
// the sharpest picture of each head angle and computes the face embeddings. If the video turns out to be unusable
// the server says what to fix and the person records it again.
class LivenessScreen extends StatefulWidget {
  const LivenessScreen({super.key});

  @override
  State<LivenessScreen> createState() => _LivenessScreenState();
}

class _Prompt {
  const _Prompt(this.text, this.seconds, this.icon);
  final String text;
  final double seconds;
  final IconData icon;
}

class _LivenessScreenState extends State<LivenessScreen> {
  // What is said and shown, in order. Total 16 seconds.
  static const _script = [
    _Prompt('Look straight at the camera', 3, Icons.face),
    _Prompt('Slowly turn your head to the left', 3.5, Icons.arrow_back),
    _Prompt('Now slowly turn to the right', 3.5, Icons.arrow_forward),
    _Prompt('Now tilt your head up', 3, Icons.arrow_upward),
    _Prompt('Now tilt your head down', 3, Icons.arrow_downward),
  ];
  static final double _total = _script.fold(0.0, (sum, p) => sum + p.seconds);

  CameraController? _camera;
  final FlutterTts _tts = FlutterTts();
  Timer? _ticker;

  String? _failure;
  bool _recording = false;
  bool _finishing = false;
  int _countdown = 0; // 3, 2, 1 before the recording starts
  double _elapsed = 0;
  int _spoken = -1; // the prompt that was last spoken

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _tts.stop();
    _camera?.dispose();
    super.dispose();
  }

  Future<void> _prepare() async {
    try {
      final cameras = await availableCameras();
      final front = cameras.where((c) => c.lensDirection == CameraLensDirection.front).firstOrNull;
      if (front == null) return _fail('No front camera is available on this device.');
      // High quality: the face must be sharp and big enough in the frames the server will pick.
      final controller = CameraController(front, ResolutionPreset.high, enableAudio: false);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _camera = controller);
      await _tts.setSpeechRate(0.45);
      await _tts.setLanguage('en-US');
    } on CameraException catch (e) {
      _fail(e.code == 'CameraAccessDenied' || e.code == 'CameraAccessDeniedWithoutPrompt'
          ? 'Camera access is turned off. Allow it in the phone Settings to record the liveness video.'
          : 'The camera could not start (${e.code}).');
    } catch (_) {
      _fail('The camera could not start.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    _ticker?.cancel();
    setState(() { _failure = message; _recording = false; _countdown = 0; });
  }

  void _say(String text) {
    // The phone's own speech engine (works offline). If it is missing the written prompt is still there.
    _tts.speak(text).catchError((Object _) => 0);
  }

  // Press Start: 3, 2, 1, then record.
  Future<void> _start() async {
    if (_camera == null || _recording || _countdown > 0) return;
    setState(() => _countdown = 3);
    _say('Get ready');
    for (var n = 3; n >= 1; n--) {
      if (!mounted) return;
      setState(() => _countdown = n);
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!mounted) return;
    try {
      await _camera!.startVideoRecording();
    } catch (_) {
      return _fail('The recording could not start.');
    }
    setState(() { _countdown = 0; _recording = true; _elapsed = 0; _spoken = -1; });
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  }

  void _tick() {
    if (!mounted || _finishing) return;
    setState(() => _elapsed += 0.1);
    final index = _promptIndex;
    if (index != _spoken && index < _script.length) {
      _spoken = index;
      _say(_script[index].text);
    }
    if (_elapsed >= _total) _finish();
  }

  int get _promptIndex {
    var t = _elapsed;
    for (var i = 0; i < _script.length; i++) {
      if (t < _script[i].seconds) return i;
      t -= _script[i].seconds;
    }
    return _script.length;
  }

  Future<void> _finish() async {
    if (_finishing) return;
    _finishing = true;
    _ticker?.cancel();
    try {
      final file = await _camera!.stopVideoRecording();
      final bytes = await file.readAsBytes();
      _say('Thank you');
      if (mounted) Navigator.pop<Uint8List>(context, bytes);
    } catch (_) {
      _finishing = false;
      _fail('The video could not be saved. Try again.');
    }
  }

  Future<void> _cancel() async {
    _ticker?.cancel();
    _finishing = true;
    try {
      if (_recording) await _camera?.stopVideoRecording();
    } catch (_) {}
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        if (camera != null && camera.value.isInitialized) Positioned.fill(child: _preview(camera)),
        Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _OvalMask(highlight: _recording ? context.colors.danger : Colors.white70)))),
        if (_countdown > 0)
          Center(child: Text('$_countdown', style: const TextStyle(color: Colors.white, fontSize: 120, fontWeight: FontWeight.bold))),
        SafeArea(
          child: Column(children: [
            Align(alignment: Alignment.centerLeft, child: TextButton(key: const Key('liveness-cancel'), onPressed: _cancel, child: const Text('Cancel', style: TextStyle(color: Colors.white, fontSize: 16)))),
            const Spacer(),
            _panel(context),
          ]),
        ),
      ]),
    );
  }

  Widget _preview(CameraController camera) {
    final size = camera.value.previewSize!; // landscape: the preview is shown rotated
    return ClipRect(
      child: FittedBox(fit: BoxFit.cover, child: SizedBox(width: size.height, height: size.width, child: CameraPreview(camera))),
    );
  }

  Widget _panel(BuildContext context) {
    final failure = _failure;
    final index = _promptIndex.clamp(0, _script.length - 1);
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      width: double.infinity,
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(AppTheme.radius)),
      child: failure != null
          ? Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.warning_amber_rounded, color: context.colors.warning, size: 32),
              const SizedBox(height: 8),
              Text(failure, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
              const SizedBox(height: 12),
              PrimaryButton(title: 'Close', onPressed: () => Navigator.pop(context)),
            ])
          : _camera == null
              ? const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()))
              : _recording
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(_script[index].icon, color: Colors.white, size: 30),
                        const SizedBox(width: 10),
                        Flexible(child: Text(_script[index].text, key: const Key('liveness-prompt'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.bold))),
                      ]),
                      const SizedBox(height: 12),
                      ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: (_elapsed / _total).clamp(0, 1), minHeight: 6, color: context.colors.danger, backgroundColor: Colors.white24)),
                      const SizedBox(height: 8),
                      Text('Recording · ${(_total - _elapsed).clamp(0, _total).ceil()} s left · keep only one face in view', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    ])
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Hold the phone at arm\'s length and put your face inside the oval.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 16)),
                      const SizedBox(height: 6),
                      Text('The recording takes ${_total.round()} seconds. The phone will tell you when to turn left, turn right, look up and look down.', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                      const SizedBox(height: 12),
                      PrimaryButton(title: _countdown > 0 ? 'Get ready...' : 'Start', onPressed: _countdown > 0 ? null : _start),
                    ]),
    );
  }
}

class _OvalMask extends CustomPainter {
  _OvalMask({required this.highlight});
  final Color highlight;

  @override
  void paint(Canvas canvas, Size size) {
    final oval = Rect.fromCenter(center: Offset(size.width / 2, size.height * 0.38), width: 260, height: 340);
    final mask = Path()
      ..addRect(Offset.zero & size)
      ..addOval(oval)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(mask, Paint()..color = Colors.black.withValues(alpha: 0.55));
    canvas.drawOval(oval, Paint()..color = highlight..style = PaintingStyle.stroke..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(covariant _OvalMask old) => old.highlight != highlight;
}
