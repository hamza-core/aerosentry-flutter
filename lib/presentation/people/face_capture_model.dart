import 'package:flutter/foundation.dart';

import '../../domain/face_capture.dart';

// PRESENTATION - runs one face capture: take a picture, ask the server about it, keep it if it is good.
// It does not know where the pictures come from (the real camera, or test pictures), so it can be tested without one.
enum FaceCaptureState { ready, capturing, finished, failed }

class FaceCaptureModel extends ChangeNotifier {
  FaceCaptureModel({
    required this.nextPicture,
    required this.check,
    this.pauseAfterGood = const Duration(milliseconds: 300),
    this.pauseAfterBad = const Duration(milliseconds: 150),
  });

  final Future<Uint8List?> Function() nextPicture; // null = no picture yet
  final Future<FaceCheck> Function(Uint8List jpeg) check;
  final Duration pauseAfterGood;
  final Duration pauseAfterBad;

  FaceCaptureState state = FaceCaptureState.ready;
  FaceCheck? look; // the latest judgement: box and what to fix
  double progress = 0; // 0 to 1, moves the instructions and the bar
  List<Uint8List> pictures = const []; // the result when finished
  String? failure;
  int _run = 0; // a new number stops the loop that is running
  bool _disposed = false;

  String get instruction => FaceCaptureRules.instruction(progress);

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void cancel() {
    _run++;
    state = FaceCaptureState.ready;
    _changed();
  }

  @override
  void dispose() {
    _run++;
    _disposed = true;
    super.dispose();
  }

  Future<void> start() async {
    final mine = ++_run;
    state = FaceCaptureState.capturing;
    look = null;
    progress = 0;
    pictures = const [];
    failure = null;
    _changed();

    final good = <CapturedFace>[];
    var lastGood = DateTime.now();
    var failures = 0;
    while (mine == _run && !FaceCaptureRules.isFinished(good.length, DateTime.now().difference(lastGood))) {
      try {
        final jpeg = await nextPicture();
        if (mine != _run) return;
        if (jpeg == null) {
          await Future<void>.delayed(pauseAfterBad);
          continue;
        }
        final result = await check(jpeg);
        if (mine != _run) return;
        failures = 0;
        look = result;
        if (result.ok) {
          good.add(CapturedFace(jpeg, result.sharpness, good.length));
          lastGood = DateTime.now();
          progress = good.length / FaceCaptureRules.candidates;
        }
        _changed();
        await Future<void>.delayed(result.ok ? pauseAfterGood : pauseAfterBad);
      } catch (e) {
        if (mine != _run) return;
        if (++failures >= 5) {
          // the camera or the server keeps failing: stop and say why
          state = FaceCaptureState.failed;
          failure = 'Capture stopped: $e';
          _changed();
          return;
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    if (mine != _run) return;
    pictures = [for (final f in FaceCaptureRules.sharpest(good)) f.jpeg];
    state = FaceCaptureState.finished;
    _changed();
  }
}
