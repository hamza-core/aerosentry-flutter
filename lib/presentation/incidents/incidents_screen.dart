import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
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
        if (loaded && incidents.isEmpty) const EmptyCard(title: 'No incidents', message: 'When a person is detected at a watched wall, the alert appears here by itself.'),
        if (active.isNotEmpty) ...[
          const SectionHeader('Active'),
          for (final i in active) IncidentCard(incident: i, onChanged: onReload),
        ],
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
        IncidentStage.resolved => context.colors.success,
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

class _IncidentDetailScreenState extends State<IncidentDetailScreen> {
  late Incident _incident = widget.incident;
  Uint8List? _picture;
  String? _pictureError;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPicture();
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
      final updated = await Session.container.incidents.close(_incident, outcome, Session.property!);
      if (mounted) setState(() => _incident = updated);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = _incident;
    final isAdmin = Session.user!.isAdmin;
    return Scaffold(
      appBar: AppBar(title: Text(i.id)),
      body: SafeArea(
        child: ScreenBody(children: [
          if (_picture != null)
            ClipRRect(borderRadius: BorderRadius.circular(AppTheme.radius), child: Image.memory(_picture!, fit: BoxFit.cover))
          else
            Container(
              height: 160,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: context.colors.videoBase, borderRadius: BorderRadius.circular(AppTheme.radius)),
              child: Text(_pictureError ?? 'Loading the picture of the alarm...', style: const TextStyle(color: Colors.white54), textAlign: TextAlign.center),
            ),
          Text(i.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          FormCard(children: [
            ValueRow(title: 'Status', value: i.stage.title, valueColor: i.isActive ? context.colors.danger : context.colors.secondaryText, showDot: true, chevron: false),
            ValueRow(title: 'Location', value: i.locationText, chevron: false),
            ValueRow(title: 'Camera', value: i.cameraName, chevron: false),
            ValueRow(title: 'Confidence', value: '${i.confidence}%', chevron: false),
            ValueRow(title: 'Started', value: dateTime(i.startedAt), chevron: false),
            if (i.closedBy != null) ValueRow(title: 'Closed by', value: i.closedBy!, chevron: false),
            ValueRow(title: 'Laser route', value: i.route.isEmpty ? 'Not linked' : i.route.map((s) => s.label).join(' → '), chevron: false),
          ]),
          const SectionHeader('Timeline'),
          FormCard(children: [
            for (final e in i.events)
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 62, child: Text(offsetText(e.time, i.startedAt), style: TextStyle(color: context.colors.secondaryText, fontSize: 13))),
                  Expanded(child: Text(e.text)),
                ]),
              ),
          ]),
          ErrorText(_error),
          if (i.isActive) ...[
            PrimaryButton(title: IncidentOutcome.resolved.buttonTitle, loading: _busy, onPressed: () => _close(IncidentOutcome.resolved)),
            SecondaryButton(title: IncidentOutcome.falseAlarm.buttonTitle, onPressed: _busy ? null : () => _close(IncidentOutcome.falseAlarm)),
            if (isAdmin) SecondaryButton(title: IncidentOutcome.escalated.buttonTitle, destructive: true, onPressed: _busy ? null : () => _close(IncidentOutcome.escalated)),
            if (!isAdmin) const FootnoteText('Only an administrator can escalate an incident to the authorities.'),
          ],
        ]),
      ),
    );
  }
}
