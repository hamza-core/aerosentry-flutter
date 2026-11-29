import '../domain/incident.dart';
import '../domain/perimeter.dart';
import '../domain/property.dart';
import 'api_errors.dart';
import 'network_layer.dart';

// DATA - the real server for incidents (a port of APIIncidentRepository.swift).
// The server calls them ALERTS and has no drone yet:
//   New or Acknowledged  -> still active (stage "Person detected")
//   Closed -> Resolved, FalseAlarm -> False alarm, Escalated -> Escalated, ConfirmedAuthorized -> Authorized person
// New alerts arrive by SignalR (AlertLive); this repository only reads the list and sends the actions.
class ApiIncidentRepository implements IncidentRepository {
  final _net = NetworkLayer.instance;
  final Map<String, String> _alertIdByCode = {};
  final Map<String, ({String status, List<Map<String, dynamic>> actions})> _history = {};

  @override
  Future<List<Incident>> incidents(Property property) => guard(() async {
        final page = await _net.get('/alerts/list', query: {'propertyId': property.id, 'pageSize': '100'}) as Map<String, dynamic>;
        var walls = <dynamic>[];
        try {
          walls = await _net.get('/walls/list', query: {'propertyId': property.id}) as List;
        } catch (_) {}
        final result = <Incident>[];
        for (final a in (page['items'] as List).cast<Map<String, dynamic>>()) {
          _alertIdByCode[a['incidentCode'] as String] = a['id'] as String;
          result.add(_incident(a, walls.cast<Map<String, dynamic>>(), await _actionsOf(a)));
        }
        return result;
      });

  // Who did what. Asked only when the alert's status changed since last time (a new alert has no history).
  Future<List<Map<String, dynamic>>> _actionsOf(Map<String, dynamic> alert) async {
    final status = alert['status'] as String;
    if (status == 'New') return [];
    final id = alert['id'] as String;
    final cached = _history[id];
    if (cached != null && cached.status == status) return cached.actions;
    List<Map<String, dynamic>> actions = [];
    try {
      actions = ((await _net.get('/alerts/list-actions', query: {'alertId': id})) as List).cast<Map<String, dynamic>>();
    } catch (_) {}
    _history[id] = (status: status, actions: actions);
    return actions;
  }

  @override
  Future<Incident> close(Incident incident, IncidentOutcome outcome, Property property, {String? note}) async {
    final action = switch (outcome) {
      IncidentOutcome.resolved => 'close',
      IncidentOutcome.falseAlarm => 'mark-false-alarm',
      IncidentOutcome.escalated => 'escalate', // admins only: a guard gets "no permission"
      IncidentOutcome.authorized => 'confirm-authorized',
    };
    final alertId = await _alertId(incident, property);
    await guard(() => _net.send('/alerts/$action', 'POST', query: {'alertId': alertId}, body: {'note': note}),
        overrides: const {403: 'You do not have permission to do this. Only an administrator can escalate.', 404: 'This incident is already closed.', 409: 'This incident is already closed.'});
    return (await incidents(property)).firstWhere((i) => i.id == incident.id, orElse: () => incident);
  }

  @override
  Future<Incident> acknowledge(Incident incident, Property property, {String? note}) async {
    final alertId = await _alertId(incident, property);
    // No override for 409: it usually means someone else took it first, and the server's own words say so.
    await guard(() => _net.send('/alerts/acknowledge', 'POST', query: {'alertId': alertId}, body: {'note': note}));
    return (await incidents(property)).firstWhere((i) => i.id == incident.id, orElse: () => incident);
  }

  @override
  Future<List<int>> snapshot(Incident incident) async {
    final picture = await guard(() => _net.getImage('/alerts/get-snapshot', query: {'alertId': incident.snapshotAlertId}));
    return picture.bytes;
  }

  Future<String> _alertId(Incident incident, Property property) async {
    if (incident.snapshotAlertId.isNotEmpty) return incident.snapshotAlertId;
    return _alertIdByCode[incident.id] ?? incident.id;
  }

  static IncidentStage _stage(String status) => switch (status) {
        'FalseAlarm' => IncidentStage.falseAlarm,
        'Escalated' => IncidentStage.escalated,
        'Closed' => IncidentStage.resolved,
        'ConfirmedAuthorized' => IncidentStage.confirmedAuthorized,
        _ => IncidentStage.detected, // New, Acknowledged
      };

  static String _sentence(Map<String, dynamic> a) {
    final what = switch ((a['action'] as String).toLowerCase()) {
      'acknowledge' => 'acknowledged the alert',
      'markfalsealarm' => 'marked it as a false alarm',
      'close' => 'closed the incident',
      'escalate' => 'escalated it to the authorities',
      'confirmauthorized' => 'confirmed it is an authorized person',
      _ => a['action'] as String,
    };
    final note = (a['note'] as String?)?.isNotEmpty == true ? ': ${a['note']}' : '';
    return '${a['byName']} (${a['byRole']}) $what$note';
  }

  // The server sends UTC times with seven fraction digits ("2026-11-22T21:34:48.1234567Z"); Dart reads up to six.
  static DateTime parseTime(String text) {
    final cut = text.replaceFirstMapped(RegExp(r'\.(\d{1,6})\d*'), (m) => '.${m[1]}');
    return (DateTime.tryParse(cut) ?? DateTime.now()).toLocal();
  }

  static Incident _incident(Map<String, dynamic> a, List<Map<String, dynamic>> walls, List<Map<String, dynamic>> actions) {
    final started = parseTime(a['createdAtUtc'] as String);
    final wall = walls.where((w) => w['id'] == a['wallId']).firstOrNull;
    final cell = wall == null ? null : (wall['cells'] as List).cast<Map<String, dynamic>>().where((c) => c['id'] == a['cellId']).firstOrNull;
    final cellText = (a['cellLabel'] as String?) ?? 'outside the cells';
    final percent = ((a['probability'] as num).toDouble() * 100).round();
    final stage = _stage(a['status'] as String);

    final events = [
      IncidentEvent(id: '${a['id']}-detected', time: started, text: 'Person detected in ${a['wallName']} / $cellText ($percent%) by ${a['cameraName']}'),
      if (a['autoResponseSkipped'] == true)
        IncidentEvent(id: '${a['id']}-skipped', time: started, text: 'Looks like an authorized person: no automatic response. A guard must confirm.'),
      for (final x in actions) IncidentEvent(id: x['id'] as String, time: parseTime(x['atUtc'] as String), text: _sentence(x)),
    ];
    final last = actions.isEmpty ? null : actions.last;
    return Incident(
      id: a['incidentCode'] as String,
      snapshotAlertId: a['id'] as String,
      wallId: a['wallId'] as String,
      wallName: a['wallName'] as String,
      cellLabel: (a['cellLabel'] as String?) ?? '—',
      cameraName: a['cameraName'] as String,
      confidence: percent,
      route: cell == null ? [] : [for (final r in (cell['route'] as List)) GridSquare((r as Map)['row'] as int, r['col'] as int)],
      stage: stage,
      startedAt: started,
      closedAt: stage.isActive || last == null ? null : parseTime(last['atUtc'] as String),
      closedBy: stage.isActive ? null : last?['byName'] as String?,
      events: events,
      acknowledgedBy: actions.where((x) => (x['action'] as String).toLowerCase() == 'acknowledge').firstOrNull?['byName'] as String?,
      recognizedPerson: a['recognizedPerson'] == null ? null : '${a['recognizedPerson']['name']} (${a['recognizedPerson']['category']})',
    );
  }
}
