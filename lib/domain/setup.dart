import 'camera.dart';
import 'errors.dart';
import 'perimeter.dart';
import 'property.dart';

// DOMAIN - how far the property setup has got. The Overview checklist and the empty states use this one model.

enum SetupStep {
  camera('Camera sources', '0 configured', 'Done'),
  wallCalibration('Wall calibration', 'Not configured', 'Done'),
  laserGrid('Laser grid', 'Not configured', 'Done'),
  mapping('Laser-grid mapping', 'Not configured', 'Done'),
  drone('Drone', 'Not registered', 'Registered'),
  automaticResponse('Automatic response', 'Not activated', 'Activated');

  const SetupStep(this.title, this.pendingText, this.doneText);
  final String title;
  final String pendingText;
  final String doneText;

  // Only the drone is optional (the same rule as the web and iOS apps): the server has no drone connection yet.
  bool get isOptional => this == SetupStep.drone;
  static List<SetupStep> get required => [for (final s in values) if (!s.isOptional) s];
}

class SetupStatus {
  const SetupStatus({this.cameraCount = 0, this.wallsCalibrated = false, this.laserGridCount = 0, this.mappingDone = false, this.droneCount = 0, this.automaticResponseOn = false});
  final int cameraCount;
  final bool wallsCalibrated;
  final int laserGridCount;
  final bool mappingDone;
  final int droneCount;
  final bool automaticResponseOn;

  bool isDone(SetupStep step) => switch (step) {
        SetupStep.camera => cameraCount > 0,
        SetupStep.wallCalibration => wallsCalibrated,
        SetupStep.laserGrid => laserGridCount > 0,
        SetupStep.mapping => mappingDone,
        SetupStep.drone => droneCount > 0,
        SetupStep.automaticResponse => automaticResponseOn,
      };

  String valueText(SetupStep step) {
    if (step == SetupStep.camera && cameraCount > 0) return '$cameraCount configured';
    if (step == SetupStep.drone) return 'Optional · not connected';
    return isDone(step) ? step.doneText : step.pendingText;
  }

  int get doneCount => SetupStep.required.where(isDone).length;
  int get totalCount => SetupStep.required.length;
  bool get isComplete => doneCount == totalCount;

  // What is still missing before the automatic response can be switched on.
  List<String> get missingForResponse =>
      [for (final s in SetupStep.required) if (s != SetupStep.automaticResponse && !isDone(s)) s.title.toLowerCase()];

  // Worked out from the real lists. The drone step is never needed: the server has no drone yet.
  static SetupStatus of({required List<Camera> cameras, required List<Wall> walls, required List<LaserGrid> grids, int droneCount = 0}) => SetupStatus(
        cameraCount: cameras.length,
        droneCount: droneCount,
        wallsCalibrated: walls.isNotEmpty && walls.every((w) => w.isMarked),
        laserGridCount: grids.length,
        mappingDone: walls.isNotEmpty && walls.every((w) => w.isMapped),
        automaticResponseOn: walls.isNotEmpty && walls.every((w) => w.detectionEnabled),
      );
}

// Automatic response: with no drone yet, switching it ON means the system starts WATCHING every wall of the property
// (the intrusion model looks at the camera pictures). A person at a watched wall raises an alert.
abstract class ResponseRepository {
  Future<void> setWatching(bool on, int thresholdPercent, Property property);
}

class ResponseService {
  ResponseService(this._repository);
  final ResponseRepository _repository;

  // The choices in the confidence menu (percent).
  static const thresholds = [50, 60, 70, 75, 80, 85, 90, 95];
  static const defaultThreshold = 85;

  // Switching it on needs the setup finished (the drone is not part of it: the server has none yet).
  Future<void> activate(SetupStatus status, int thresholdPercent, Property property) {
    final missing = status.missingForResponse;
    if (missing.isNotEmpty) throw AppException('Finish the setup before activating: ${missing.join(', ')}.');
    return _repository.setWatching(true, thresholdPercent, property);
  }

  Future<void> deactivate(Property property) => _repository.setWatching(false, defaultThreshold, property);
}
