import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/alert_live.dart';
import '../../data/network_layer.dart';
import '../../domain/camera.dart';
import '../cameras/live_video.dart';
import '../../domain/incident.dart';
import '../session.dart';

// The Incidents tab: the active incident on top, the history below. New alerts arrive by push (the shell reloads).
class IncidentsScreen extends StatelessWidget {
  const IncidentsScreen({super.key, required this.incidents, required this.loaded, required this.onReload});
  final List<Incident> incidents;
  final bool loaded;
  final Future<void> Function() onReload;

  @override
  Widget build(BuildContext context) {
    final active = incidents.where((i) => i.isActive).toList();
    final history = incidents.where((i) => !i.isActive).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Incidents')),
      body: ScreenBody(onRefresh: onReload, children: [
        if (loaded) const SectionHeader('Active'),
        if (loaded && active.isEmpty) const EmptyCard(title: 'No active incidents', message: 'Incidents will appear here when the system detects activity.'),
        for (final i in active) IncidentCard(incident: i, onChanged: onReload),
        if (history.isNotEmpty) ...[
          const SectionHeader('History'),
          FormCard(children: [
            for (final i in history)
              ListTile(
                key: Key('history-${i.id}'),
                title: Text('${i.id} · ${i.locationText}'),
                subtitle: Text('${dateTime(i.startedAt)}${i.closedBy == null ? '' : ' · ${i.closedBy}'}'),
                trailing: Text(i.stage.title, style: TextStyle(color: _color(context, i.stage))),
                onTap: () => open(context, i, onReload),
              ),
          ]),
        ],
      ]),
    );
  }

  static Color _color(BuildContext context, IncidentStage s) => switch (s) {
        IncidentStage.detected => context.colors.danger,
        IncidentStage.resolved || IncidentStage.confirmedAuthorized => context.colors.success,
        IncidentStage.falseAlarm => context.colors.secondaryText,
        IncidentStage.escalated => context.colors.warning,
      };

  static Future<void> open(BuildContext context, Incident i, Future<void> Function() onChanged) async {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => IncidentDetailScreen(incident: i)));
    await onChanged();
  }
}

class IncidentCard extends StatelessWidget {
  const IncidentCard({super.key, required this.incident, required this.onChanged});
  final Incident incident;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
        key: Key('active-${incident.id}'),
        onTap: () => IncidentsScreen.open(context, incident, onChanged),
        borderRadius: BorderRadius.circular(AppTheme.radius),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.colors.card,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(color: context.colors.danger, width: 1.5),
          ),
          child: Row(children: [
            Icon(Icons.warning_amber_rounded, color: context.colors.danger, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(incident.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                Text('${incident.id} · ${incident.locationText}', style: TextStyle(color: context.colors.secondaryText)),
                Text('${incident.confidence}% · ${incident.cameraName} · ${timeOnly(incident.startedAt)}', style: TextStyle(fontSize: 13, color: context.colors.secondaryText)),
              ]),
            ),
            Icon(Icons.chevron_right, color: context.colors.secondaryText),
          ]),
        ),
      );
}

// One incident: details, the picture taken at the moment of the alarm, the timeline, and the actions.
class IncidentDetailScreen extends StatefulWidget {
  const IncidentDetailScreen({super.key, required this.incident});
  final Incident incident;

  @override
  State<IncidentDetailScreen> createState() => _IncidentDetailScreenState();
}

// While an incident is on, the camera that saw the person plays the server's live preview, where the camera worker has
// drawn the boxes round the people.
String _previewUrl(Incident i) => Uri.parse('${NetworkLayer.instance.serverUrl}/api/v1/detection/preview')
    .replace(queryParameters: {'propertyId': Session.property!.id, 'wallId': i.wallId}).toString();

class _IncidentDetailScreenState extends State<IncidentDetailScreen> {
  late Incident _incident = widget.incident;
  Uint8List? _picture;
  String? _pictureError;
  bool _busy = false;
  String? _error;
  final _note = TextEditingController();
  List<Camera> _cameras = [];
  StreamSubscription<void>? _live;

  @override
  void initState() {
    super.initState();
    _loadPicture();
    _loadCameras();
    // Someone else may acknowledge or close it while this screen is open.
    _live = AlertLive.instance.changes.listen((_) => _refresh());
  }

  @override
  void dispose() {
    _live?.cancel();
    _note.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final all = await Session.container.incidents.incidents(Session.property!);
      final fresh = all.where((x) => x.id == _incident.id).firstOrNull;
      if (fresh != null && mounted) setState(() => _incident = fresh);
    } catch (_) {} // keep what is shown
  }

  Future<void> _loadCameras() async {
    try {
      final list = await Session.container.cameras.cameras(Session.property!);
      if (mounted) setState(() => _cameras = list);
    } catch (_) {}
  }

  Future<void> _loadPicture() async {
    try {
      final bytes = await Session.container.incidents.snapshot(_incident);
      if (mounted) setState(() => _picture = Uint8List.fromList(bytes));
    } catch (e) {
      if (mounted) setState(() => _pictureError = e.toString());
    }
  }

  Future<void> _close(IncidentOutcome outcome) async {
    final ok = await confirm(context, title: outcome.confirmTitle, message: outcome.confirmMessage, action: outcome.confirmButton, destructive: outcome == IncidentOutcome.escalated);
    if (!ok) return;
    setState(() { _busy = true; _error = null; });
    try {
      final updated = await Session.container.incidents.close(_incident, outcome, Session.property!, note: _note.text);
      if (mounted) setState(() { _incident = updated; _note.clear(); });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _acknowledge() async {
    setState(() { _busy = true; _error = null; });
    try {
      final updated = await Session.container.incidents.acknowledge(_incident, Session.property!, note: _note.text);
      if (mounted) setState(() { _incident = updated; _note.clear(); });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _outcomeRow(IncidentOutcome outcome) => ValueRow(title: outcome.buttonTitle, onTap: _busy ? null : () => _close(outcome));

  @override
  Widget build(BuildContext context) {
    final i = _incident;
    final isAdmin = Session.user!.isAdmin;
    return Scaffold(
      appBar: AppBar(title: Text(i.id)),
      body: SafeArea(
        child: ScreenBody(children: [
          if (i.recognizedPerson != null && i.isActive)
            NoticeCard(title: 'Looks like ${i.recognizedPerson}', message: 'Look at the picture, then confirm. The system can be wrong.'),
          const SectionHeader('Alarm picture'),
          if (_picture != null)
            ClipRRect(borderRadius: BorderRadius.circular(AppTheme.radius), child: Image.memory(_picture!, fit: BoxFit.cover))
          else
            Container(
              height: 160,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: context.colors.videoBase, borderRadius: BorderRadius.circular(AppTheme.radius)),
              child: Text(_pictureError ?? 'Loading the picture of the alarm...', style: const TextStyle(color: Colors.white54), textAlign: TextAlign.center),
            ),
          const FootnoteText('Taken at the moment of the alarm.'),
          if (i.isActive && _cameras.any((c) => c.name == i.cameraName)) ...[
            const SectionHeader('Camera now'),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.radius),
              child: AspectRatio(aspectRatio: 16 / 9, child: LiveVideo(camera: _cameras.firstWhere((c) => c.name == i.cameraName), previewUrl: _previewUrl(i))),
            ),
          ],
          SectionHeader(i.stage.title),
          FormCard(children: [
            ValueRow(title: 'Location', value: i.locationText, chevron: false),
            ValueRow(title: 'Camera', value: i.cameraName, chevron: false),
            ValueRow(title: 'Confidence', value: '${i.confidence}%', chevron: false),
            ValueRow(title: 'Time', value: dateTime(i.startedAt), chevron: false),
            if (i.acknowledgedBy != null) ValueRow(title: 'Acknowledged by', value: i.acknowledgedBy!, chevron: false),
            if (!i.isActive) ValueRow(title: i.stage == IncidentStage.escalated ? 'Escalated by' : 'Closed by', value: i.closedBy ?? '—', chevron: false),
          ]),
          if (i.isActive) const SectionHeader('Respond'),
          if (i.stage == IncidentStage.escalated) const SectionHeader('Close incident'),
          if (i.isActive || i.stage == IncidentStage.escalated)
            FormCard(children: [LabeledFieldRow(label: 'Note', controller: _note, hint: 'Optional, saved in the history', fieldKey: const Key('incident-note'))]),
          ErrorText(_error),
          if (i.isActive) ...[
            if (i.acknowledgedBy == null) PrimaryButton(title: 'Acknowledge: I Am On It', loading: _busy, onPressed: _acknowledge),
            FormCard(children: [
              _outcomeRow(IncidentOutcome.resolved),
              _outcomeRow(IncidentOutcome.authorized),
              _outcomeRow(IncidentOutcome.falseAlarm),
              if (isAdmin) _outcomeRow(IncidentOutcome.escalated),
            ]),
            if (!isAdmin) const FootnoteText('Only an administrator can escalate an incident to the authorities.'),
            const FootnoteText('No drone is connected, so none is sent.'),
          ],
          // After the authorities have dealt with it, the incident is closed for good.
          if (i.stage == IncidentStage.escalated)
            PrimaryButton(title: 'Resolved: Close Incident', loading: _busy, onPressed: () => _close(IncidentOutcome.resolved)),
          const SectionHeader('History'),
          FormCard(children: [
            for (final e in i.events)
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(timeOnly(e.time), style: TextStyle(color: context.colors.secondaryText, fontSize: 13)),
                  Text(e.text),
                ]),
              ),
          ]),
        ]),
      ),
    );
  }
}
