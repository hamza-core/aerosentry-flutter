import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/drone.dart';
import '../../domain/perimeter.dart';
import '../session.dart';

// The Drones tab. DEMO data: the server has no drone feature yet, so drones are kept on this phone.
class DronesScreen extends StatelessWidget {
  const DronesScreen({super.key, required this.drones, required this.grids, required this.loaded, required this.onReload});
  final List<Drone> drones;
  final List<LaserGrid> grids;
  final bool loaded;
  final Future<void> Function() onReload;

  @override
  Widget build(BuildContext context) {
    final isAdmin = Session.user!.isAdmin;
    return Scaffold(
      appBar: AppBar(title: const Text('Drones')),
      body: ScreenBody(onRefresh: onReload, children: [
        const DemoNotice('Demo data: the server has no drone feature yet, so drones are kept on this phone and the preflight check is simulated.'),
        const SectionHeader('Fleet'),
        if (loaded && drones.isEmpty) const EmptyCard(title: 'No drone yet', message: 'Drones here are demo data only. Detection and alerts work without a drone.'),
        if (drones.isNotEmpty)
          FormCard(children: [
            for (final d in drones)
              ListTile(
                key: Key('drone-${d.name}'),
                leading: Icon(Icons.flight, color: context.accent),
                title: Text(d.name),
                subtitle: Text(d.subtitle),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.circle, size: 9, color: d.state == DroneState.dockedReady ? context.colors.success : context.colors.danger),
                  const SizedBox(width: 6),
                  Text(d.state.title, style: TextStyle(fontSize: 13, color: context.colors.secondaryText)),
                  Icon(Icons.chevron_right, color: context.colors.secondaryText),
                ]),
                onTap: () async {
                  await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => DroneDetailScreen(drone: d, grids: grids)));
                  await onReload();
                },
              ),
          ]),
        if (isAdmin)
          PrimaryButton(
            title: 'Add Drone',
            onPressed: () async {
              await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => AddDroneScreen(grids: grids, suggestedName: 'Drone ${drones.length + 1}')));
              await onReload();
            },
          ),
      ]),
    );
  }
}

// A yellow-ish note shown wherever the data is not real.
class DemoNotice extends StatelessWidget {
  const DemoNotice(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: context.colors.warning.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppTheme.radius)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.science_outlined, size: 20, color: context.colors.warning),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ]),
      );
}

class DroneDetailScreen extends StatelessWidget {
  const DroneDetailScreen({super.key, required this.drone, required this.grids});
  final Drone drone;
  final List<LaserGrid> grids;

  @override
  Widget build(BuildContext context) {
    final grid = grids.where((g) => g.id == drone.laserGridId).firstOrNull;
    final ok = context.colors.success;
    final isAdmin = Session.user!.isAdmin;
    return Scaffold(
      appBar: AppBar(title: Text(drone.name)),
      body: SafeArea(
        child: ScreenBody(children: [
          const DemoNotice('Demo data: these values are not read from a real drone.'),
          FormCard(children: [
            ValueRow(title: 'Status', value: drone.state.title, valueColor: drone.state == DroneState.dockedReady ? ok : context.colors.danger, showDot: true, chevron: false),
            ValueRow(title: 'Battery', value: '${drone.batteryPercent}%', valueColor: drone.batteryPercent > 30 ? ok : context.colors.danger, chevron: false),
            ValueRow(title: 'Model', value: drone.model, chevron: false),
            ValueRow(title: 'Telemetry', value: drone.telemetryAddress, chevron: false),
          ]),
          const SectionHeader('Navigation'),
          FormCard(children: [
            ValueRow(title: 'Laser grid', value: grid?.name ?? 'Unknown', chevron: false),
            ValueRow(title: 'Home cell', value: '(${drone.homeCell.label})', chevron: false),
            ValueRow(title: 'Grid position', value: 'Docked (${drone.homeCell.label})', chevron: false),
          ]),
          if (isAdmin) ...[
            SecondaryButton(
              title: 'Edit Drone',
              onPressed: () async {
                await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => AddDroneScreen(grids: grids, suggestedName: drone.name, editing: drone)));
                if (context.mounted) Navigator.pop(context);
              },
            ),
            SecondaryButton(
              title: 'Remove Drone',
              destructive: true,
              onPressed: () async {
                final ok = await confirm(context, title: 'Remove ${drone.name}?', message: 'The drone is removed from this property.', action: 'Remove', destructive: true);
                if (!ok || !context.mounted) return;
                await Session.container.drones.delete(drone, Session.property!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ],
        ]),
      ),
    );
  }
}

// Add or edit a drone: name, model, telemetry address, the laser grid it navigates with, the square it docks on,
// then "Connect & Test" (a simulated preflight check) and Save.
class AddDroneScreen extends StatefulWidget {
  const AddDroneScreen({super.key, required this.grids, required this.suggestedName, this.editing});
  final List<LaserGrid> grids;
  final String suggestedName;
  final Drone? editing;

  @override
  State<AddDroneScreen> createState() => _AddDroneScreenState();
}

class _AddDroneScreenState extends State<AddDroneScreen> {
  late final _name = TextEditingController(text: widget.suggestedName);
  late final _model = TextEditingController(text: widget.editing?.model ?? '');
  late final _telemetry = TextEditingController(text: widget.editing?.telemetryAddress ?? '');
  late String? _gridId = widget.editing?.laserGridId ?? (widget.grids.length == 1 ? widget.grids.first.id : null);
  late GridSquare? _home = widget.editing?.homeCell;
  Drone? _prepared;
  DroneCheck? _check;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _model, _telemetry]) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed() => setState(() { _prepared = null; _check = null; });

  Future<void> _test() async {
    setState(() { _busy = true; _error = null; _check = null; });
    final form = DroneForm()
      ..editingId = widget.editing?.id
      ..name = _name.text
      ..model = _model.text
      ..telemetry = _telemetry.text
      ..laserGridId = _gridId
      ..homeCell = _home;
    final service = Session.container.drones;
    try {
      final drone = await service.prepare(form, widget.grids, Session.property!);
      final check = await service.check(drone);
      if (mounted) setState(() { _prepared = drone; _check = check; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; });
    try {
      await Session.container.drones.save(_prepared!, _check!, Session.property!);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final grid = widget.grids.where((g) => g.id == _gridId).firstOrNull;
    final check = _check;
    return Scaffold(
      appBar: AppBar(title: Text(widget.editing == null ? 'Add Drone' : 'Edit Drone')),
      body: SafeArea(
        child: ScreenBody(children: [
          const DemoNotice('Demo: the drone is stored on this phone and "Connect & Test" is simulated. A telemetry host ending in .99 shows the "could not reach" error.'),
          FormCard(children: [
            LabeledFieldRow(label: 'Name', controller: _name, hint: 'Drone 1', onChanged: (_) => _changed(), fieldKey: const Key('drone-name')),
            LabeledFieldRow(label: 'Model', controller: _model, hint: 'Quad X', onChanged: (_) => _changed(), fieldKey: const Key('drone-model')),
            LabeledFieldRow(label: 'Telemetry', controller: _telemetry, hint: '192.168.1.80:14550', keyboard: TextInputType.url, onChanged: (_) => _changed(), fieldKey: const Key('drone-telemetry')),
          ]),
          const SectionHeader('Laser grid'),
          if (widget.grids.isEmpty)
            const EmptyCard(title: 'No laser grids yet', message: 'Add a laser grid in the Perimeter tab first.')
          else
            FormCard(children: [
              for (final g in widget.grids)
                ListTile(
                  key: Key('drone-grid-${g.name}'),
                  title: Text(g.name),
                  subtitle: Text(g.sizeText),
                  trailing: _gridId == g.id ? Icon(Icons.check, color: context.accent) : null,
                  onTap: () => setState(() { _gridId = g.id; _home = null; _prepared = null; _check = null; }),
                ),
            ]),
          if (grid != null) ...[
            const SectionHeader('Dock square (row 0 is nearest the wall)'),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
              child: Column(children: [
                for (var row = 0; row < grid.rows; row++)
                  Row(children: [
                    for (var col = 0; col < grid.columns; col++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: GestureDetector(
                              key: Key('dock-$row-$col'),
                              onTap: () => setState(() { _home = GridSquare(row, col); _prepared = null; _check = null; }),
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _home == GridSquare(row, col) ? context.accent : context.colors.videoBase.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: context.colors.border),
                                ),
                                child: _home == GridSquare(row, col) ? const Icon(Icons.flight, color: Colors.white, size: 16) : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ]),
              ]),
            ),
            FootnoteText(_home == null ? 'Tap the square where the drone is docked.' : 'Docked on square (${_home!.label}).'),
          ],
          if (check != null) ...[
            const SectionHeader('Preflight (simulated)'),
            FormCard(children: [
              ValueRow(title: 'Battery', value: '${check.batteryPercent}%', valueColor: check.batteryOk ? context.colors.success : context.colors.danger, showDot: true, chevron: false),
              ValueRow(title: 'Camera', value: check.cameraWorks ? 'Works' : 'Failed', valueColor: check.cameraWorks ? context.colors.success : context.colors.danger, showDot: true, chevron: false),
              ValueRow(title: 'Laser grid', value: check.gridOnline ? 'Online' : 'Offline', valueColor: check.gridOnline ? context.colors.success : context.colors.danger, showDot: true, chevron: false),
            ]),
          ],
          ErrorText(_error),
          if (check != null && check.passed)
            PrimaryButton(title: 'Save Drone', loading: _busy, onPressed: _save)
          else
            PrimaryButton(title: 'Connect & Test', loading: _busy, onPressed: _test),
        ]),
      ),
    );
  }
}
