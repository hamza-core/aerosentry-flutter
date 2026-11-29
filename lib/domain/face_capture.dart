// DOMAIN - capturing a face for an authorized person (the same rules as the web and iOS apps).
//
// The screen only tells the person how to move their head. Behind it: a picture counts when the server sees exactly ONE
// face that is big enough; up to `candidates` good pictures are taken and the `target` sharpest are kept.
// None of those numbers is shown to the person.
import 'dart:typed_data';

// The server's judgement of one live picture.
class FaceCheck {
  const FaceCheck({required this.ok, required this.message, this.box, this.sharpness = 0});
  final bool ok;
  final String message; // what to fix when not ok, for example "Please step closer"
  final List<double>? box; // the face: [left, top, right, bottom] as fractions of the picture
  final double sharpness;
}

class CapturedFace {
  const CapturedFace(this.jpeg, this.sharpness, this.order);
  final Uint8List jpeg;
  final double sharpness;
  final int order; // the position in time
}

class FaceCaptureRules {
  static const target = 30; // what the server needs
  static const candidates = 45; // take more than that, so there is a choice
  static const enoughAfter = Duration(seconds: 12); // with `target` pictures, stop when no new good one arrives for this long

  // The head turns are SMALL on purpose: the server checks that every picture shows the same face.
  // We trust the person to follow; the head angle is not measured.
  static const instructions = [
    'Look straight at the camera',
    'Turn your head a little to the left',
    'Turn your head a little to the right',
    'Lift your chin a little',
    'Lower your chin a little',
  ];

  // `done` = how far the capture is, from 0 to 1.
  static String instruction(double done) => instructions[(done * instructions.length).floor().clamp(0, instructions.length - 1)];

  static bool isFinished(int good, Duration sinceLastGood) => good >= candidates || (good >= target && sinceLastGood > enoughAfter);

  // The `target` sharpest pictures, back in the order they were taken.
  static List<CapturedFace> sharpest(List<CapturedFace> faces) {
    final chosen = ([...faces]..sort((a, b) => b.sharpness.compareTo(a.sharpness))).take(target).toList();
    return chosen..sort((a, b) => a.order.compareTo(b.order));
  }
}
