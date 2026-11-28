import 'errors.dart';
import 'perimeter.dart';
import 'property.dart';

// DOMAIN - incidents (a person detected at the perimeter). The server calls them ALERTS; there is no drone yet.

enum IncidentStage {
  detected('Person detected', true),
  resolved('Resolved', false),
  falseAlarm('False alarm', false),
  escalated('Escalated', false);

  const IncidentStage(this.title, this.isActive);
  final String title;
  final bool isActive;
}

// How an operator closes an incident.
enum IncidentOutcome {
  resolved(IncidentStage.resolved, 'Resolved', 'Close incident?', 'The incident will be saved to history as resolved.', 'Close Incident'),
  falseAlarm(IncidentStage.falseAlarm, 'False alarm', 'Mark as false alarm?', 'The incident will be saved to history as a false alarm.', 'False Alarm'),
  escalated(IncidentStage.escalated, 'Escalate to authority', 'Escalate incident?', 'The incident will be passed to the authorities and saved to history as escalated.', 'Escalate');

  const IncidentOutcome(this.stage, this.buttonTitle, this.confirmTitle, this.confirmMessage, this.confirmButton);
  final IncidentStage stage;
  final String buttonTitle;
  final String confirmTitle;
  final String confirmMessage;
  final String confirmButton;
}

class IncidentEvent {
  const IncidentEvent({required this.id, required this.time, required this.text});
  final String id;
  final DateTime time;
  final String text;
}

class Incident {
  const Incident({
    required this.id,
    required this.wallId,
    required this.wallName,
    required this.cellLabel,
    required this.cameraName,
    required this.confidence,
    required this.route,
    required this.stage,
    required this.startedAt,
    this.closedAt,
    this.closedBy,
    this.events = const [],
    this.snapshotAlertId = '',
  });

  final String id; // "INC-0042"
  final String wallId;
  final String wallName;
  final String cellLabel; // "A2"
  final String cameraName;
  final int confidence; // percent
  final List<GridSquare> route; // laser squares the drone will follow (from the cell)
  final IncidentStage stage;
  final DateTime startedAt;
  final DateTime? closedAt;
  final String? closedBy;
  final List<IncidentEvent> events;
  final String snapshotAlertId; // the server's id of the alert (to fetch the picture of the moment)

  bool get isActive => stage.isActive;
  String get title => 'Person detected in $cellLabel';
  String get locationText => '$wallName / $cellLabel';
}

abstract class IncidentRepository {
  Future<List<Incident>> incidents(Property property);
  Future<Incident> close(Incident incident, IncidentOutcome outcome, Property property);
  Future<List<int>> snapshot(Incident incident); // the picture taken at the moment of the alarm (JPEG)
}

class IncidentService {
  IncidentService(this._repository);
  final IncidentRepository _repository;

  Future<List<Incident>> incidents(Property property) => _repository.incidents(property);

  Future<Incident> close(Incident incident, IncidentOutcome outcome, Property property) {
    if (!incident.isActive) throw const AppException('This incident is already closed.');
    return _repository.close(incident, outcome, property);
  }

  Future<List<int>> snapshot(Incident incident) => _repository.snapshot(incident);
}
