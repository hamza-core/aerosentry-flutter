import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/alert_live.dart';
import '../../data/api_laser_repository.dart';
import '../../domain/laser.dart';
import '../../domain/perimeter.dart';
import '../session.dart';

// The live laser grid (same as the web app's Laser grid page): which beams are cut right now, the cell someone is in,
// and where each drone is. The server pushes every change, so the picture moves by itself.
// Admins can test without the lasers: tap a cell to put a person there, tap a beam to cut / restore only that beam.
class LaserLiveScreen extends StatefulWidget {
  const LaserLiveScreen({super.key, required this.grids});
  final List<LaserGrid> grids;

  @override
  State<LaserLiveScreen> createState() => _LaserLiveScreenState();
}

class _LaserLiveScreenState extends State<LaserLiveScreen> {
  final _repo = ApiLaserRepository();
  String? _gridId;
  LaserState? _state;
  List<LaserCut> _cuts = [];
  List<DroneLive> _drones = [];
  bool _dronesLoaded = false;
  String? _error;
  bool _busy = false;
  StreamSubscription<Map<String, dynamic>>? _laserSub;
  StreamSubscription<Map<String, dynamic>>? _droneSub;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    if (widget.grids.isNotEmpty) _gridId = widget.grids.first.id;
    _load();
    // pushed by the server: a new laser state, or a drone that moved
    _laserSub = AlertLive.instance.laserStates.listen((json) {
      if (json['gridId'] != _gridId || !mounted) return;
      final state = LaserState.fromJson(json);
      setState(() => _state = state);
      if (state.cutX.isNotEmpty || state.cutY.isNotEmpty) _loadCuts();
    });
    _droneSub = AlertLive.instance.droneStatuses.listen((json) {
      if (!mounted) return;
      final drone = DroneLive.fromJson(json);
      setState(() => _drones = [for (final d in _drones) d.droneId == drone.droneId ? drone : d]);
    });
    // keeps "last seen ... s ago" fresh
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _laserSub?.cancel();
    _droneSub?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final gridId = _gridId;
    if (gridId == null) return;
    final property = Session.property!;
    try {
      final state = await _repo.live(property, gridId);
      final drones = await _repo.drones(property);
      if (!mounted) return;
      setState(() { _state = state; _drones = drones; _dronesLoaded = true; _error = null; });
      await _loadCuts();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _loadCuts() async {
    final gridId = _gridId;
    if (gridId == null) return;
    try {
      final cuts = await _repo.cuts(Session.property!, gridId);
      if (mounted) setState(() => _cuts = cuts);
    } catch (_) {} // the next cut tries again
  }

  Future<void> _simulate(List<int> cutX, List<int> cutY) async {
    final gridId = _gridId;
    if (gridId == null || _busy) return;
    setState(() => _busy = true);
    try {
      final state = await _repo.simulate(Session.property!, gridId, cutX, cutY);
      if (mounted) setState(() { _state = state; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // a person in cell (x, y) = X beam x and Y beam y are cut
  void _pickCell(int x, int y) => _simulate([x], [y]);

  // cut or restore ONE beam, keeping the others as they are
  void _pickBeam(String axis, int n) {
    final state = _state!;
    List<int> flip(List<int> list) => list.contains(n) ? list.where((v) => v != n).toList() : [...list, n];
    _simulate(axis == 'X' ? flip(state.cutX) : state.cutX, axis == 'Y' ? flip(state.cutY) : state.cutY);
  }

  void _chooseGrid(String id) {
    setState(() { _gridId = id; _state = null; _cuts = []; });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = Session.user!.isAdmin;
    final state = _state;
    return Scaffold(
      appBar: AppBar(title: const Text('Laser grid · live')),
      body: ScreenBody(onRefresh: _load, children: [
        if (widget.grids.isEmpty)
          const EmptyCard(title: 'No laser grids yet', message: 'Add a laser grid in the Perimeter tab, and enter the Device ID of its ESP32 on the web app.')
        else ...[
          if (widget.grids.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SegmentedButton<String>(
                segments: [for (final g in widget.grids) ButtonSegment(value: g.id, label: Text(g.name))],
                selected: {_gridId!},
                onSelectionChanged: (s) => _chooseGrid(s.first),
              ),
            ),
          ErrorText(_error),
          if (state == null)
            const Center(child: Padding(padding: EdgeInsets.all(30), child: CircularProgressIndicator()))
          else
            ..._panel(context, state, isAdmin),
        ],
      ]),
    );
  }

  List<Widget> _panel(BuildContext context, LaserState state, bool isAdmin) {
    final myDrones = _drones.where((d) => d.laserGridId == state.gridId).toList();
    final seen = state.lastSeenUtc == null ? null : DateTime.now().toUtc().difference(state.lastSeenUtc!).inSeconds;
    final lasers = state.deviceId == null ? 'No ESP32 linked' : (state.online ? 'Lasers online' : 'Lasers offline');
    final lasersColor = state.deviceId == null ? context.colors.secondaryText : (state.online ? context.colors.success : context.colors.danger);
    return [
      SectionHeader('${state.gridName} · ${state.columns} × ${state.rows} beams, ${meters(state.squareSizeMeters)} m apart'),
      Container(
        padding: const EdgeInsets.all(10),
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          StatusDot(text: lasers, color: lasersColor),
          const SizedBox(height: 8),
          LaserGridView(
            key: const Key('laser-grid'),
            state: state,
            drones: myDrones,
            onPickCell: isAdmin ? _pickCell : null,
            onPickBeam: isAdmin ? _pickBeam : null,
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 14, runSpacing: 4, children: [
            _legend(const Color(0x332E7D32), 'Drone home (0,0)'),
            _legend(const Color(0xFFFF6B6B), 'Beam fine', line: true),
            _legend(const Color(0xFFD50000), 'Beam cut', line: true),
            _legend(const Color(0xFFD50000), 'Someone here'),
          ]),
        ]),
      ),
      if (isAdmin) ...[
        const FootnoteText("Test without the lasers: tap a cell to put a person there (it cuts the two beams on that cell's far edges), or tap one beam to cut / restore only that beam."),
        SecondaryButton(title: _busy ? 'Working…' : 'Clear all beams', onPressed: () => _simulate([], [])),
      ],
      const SectionHeader('Position'),
      FormCard(children: [
        ValueRow(
          key: const Key('laser-position'),
          title: 'Intruder',
          value: state.positionText,
          valueColor: state.points.isNotEmpty ? context.colors.danger : null,
          chevron: false,
        ),
        for (final p in state.points)
          ValueRow(title: 'Cell (${p.x},${p.y}) middle', value: '${meters(p.xMeters)} m, ${meters(p.yMeters)} m', chevron: false),
        ValueRow(title: 'Cut X beams', value: state.cutX.isEmpty ? 'none' : state.cutX.map((v) => 'x$v').join(', '), chevron: false),
        ValueRow(title: 'Cut Y beams', value: state.cutY.isEmpty ? 'none' : state.cutY.map((v) => 'y$v').join(', '), chevron: false),
        ValueRow(
          title: 'ESP32',
          value: state.deviceId == null ? 'not linked' : '${state.deviceId} · ${seen == null ? 'never seen' : 'seen ${seen}s ago'}',
          chevron: false,
        ),
        ValueRow(title: 'Source', value: state.simulated ? 'Simulated' : 'Lasers', chevron: false),
        for (final d in myDrones) ValueRow(title: d.name, value: '${d.statusText} · beams ${d.countX},${d.countY}', chevron: false),
      ]),
      if (_dronesLoaded && myDrones.isEmpty)
        FootnoteText(isAdmin
            ? 'No drone flies over this grid, so nothing is sent when someone is found. Add one on the web app (Drones page).'
            : 'No drone flies over this grid. Ask your administrator to add one.'),
      const SectionHeader('Recent cuts'),
      if (_cuts.isEmpty)
        const EmptyCard(title: 'No cuts yet', message: 'When someone crosses a beam it is listed here.')
      else
        FormCard(children: [
          for (final c in _cuts.take(15))
            TwoLineRow(
              title: c.x == null ? '—  ${c.beamsText}' : 'Cell (${c.x},${c.y})  ${c.beamsText}',
              subtitle: '${_time(c.atUtc)}${c.simulated ? ' · simulated' : ''}',
            ),
        ]),
    ];
  }

  Widget _legend(Color color, String text, {bool line = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: line ? 16 : 12, height: line ? 3 : 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(line ? 1 : 6))),
        const SizedBox(width: 5),
        Text(text, style: TextStyle(fontSize: 12, color: context.colors.secondaryText)),
      ]);

  static String _time(DateTime utc) {
    final t = utc.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }
}

// ------------------------------------------------------------------------------------------------------------------
// The drawing: the grid seen from above, lasers on the TOP and LEFT edges, receivers opposite.
// Drawing positions run left to right / top to bottom; drone numbers are flipped to match the drone's corner.
class _Geometry {
  _Geometry(this.state)
      : flipX = state.originCorner == 'TopRight' || state.originCorner == 'BottomRight',
        flipY = state.originCorner == 'BottomLeft' || state.originCorner == 'BottomRight';

  static const cell = 64.0; // drawing units per cell
  static const pad = 44.0; // room for the lasers, receivers and labels

  final LaserState state;
  final bool flipX;
  final bool flipY;

  int get cols => state.columns;
  int get rows => state.rows;
  double get groundW => (cols + 1) * cell;
  double get groundH => (rows + 1) * cell;
  double get width => groundW + pad * 2;
  double get height => groundH + pad * 2;

  int beamX(int i) => flipX ? cols - 1 - i : i; // drawing beam i -> drone beam number (and back)
  int beamY(int j) => flipY ? rows - 1 - j : j;
  double cellX(double c) => flipX ? cols - c : c; // drawing cell <-> drone cell (works for half-way positions too)
  double cellY(double c) => flipY ? rows - c : c;
  double bx(int i) => pad + (i + 1) * cell; // drawing beam i sits between cell i and cell i + 1
  double by(int j) => pad + (j + 1) * cell;
}

class LaserGridView extends StatelessWidget {
  const LaserGridView({super.key, required this.state, this.drones = const [], this.onPickCell, this.onPickBeam});
  final LaserState state;
  final List<DroneLive> drones;
  final void Function(int x, int y)? onPickCell;
  final void Function(String axis, int n)? onPickBeam;

  // A tap: near a beam (inside the ground) = that beam; otherwise the cell under the finger.
  void _tap(Offset p, _Geometry g) {
    final insideGround = p.dx >= _Geometry.pad && p.dx <= _Geometry.pad + g.groundW && p.dy >= _Geometry.pad && p.dy <= _Geometry.pad + g.groundH;
    const near = 9.0;
    if (onPickBeam != null) {
      for (var i = 0; i < g.cols; i++) {
        if ((p.dx - g.bx(i)).abs() < near && (p.dy >= _Geometry.pad - 30 && p.dy <= _Geometry.pad + g.groundH + 22)) {
          onPickBeam!('X', g.beamX(i));
          return;
        }
      }
      for (var j = 0; j < g.rows; j++) {
        if ((p.dy - g.by(j)).abs() < near && (p.dx >= _Geometry.pad - 40 && p.dx <= _Geometry.pad + g.groundW + 22)) {
          onPickBeam!('Y', g.beamY(j));
          return;
        }
      }
    }
    if (onPickCell == null || !insideGround) return;
    final c = ((p.dx - _Geometry.pad) / _Geometry.cell).floor();
    final r = ((p.dy - _Geometry.pad) / _Geometry.cell).floor();
    final x = g.cellX(c.toDouble()).round();
    final y = g.cellY(r.toDouble()).round();
    if (x >= g.cols || y >= g.rows) return; // no beam beyond the last row / column: the lasers cannot find a person here
    onPickCell!(x, y);
  }

  @override
  Widget build(BuildContext context) {
    final g = _Geometry(state);
    return LayoutBuilder(builder: (context, box) {
      final scale = box.maxWidth / g.width;
      return GestureDetector(
        onTapUp: (d) => _tap(d.localPosition / scale, g),
        child: SizedBox(
          width: box.maxWidth,
          height: g.height * scale,
          child: CustomPaint(painter: _LaserPainter(g, drones, scale, Theme.of(context).brightness == Brightness.dark)),
        ),
      );
    });
  }
}

class _LaserPainter extends CustomPainter {
  _LaserPainter(this.g, this.drones, this.scale, this.dark);
  final _Geometry g;
  final List<DroneLive> drones;
  final double scale;
  final bool dark;

  static const beamColor = Color(0xFFFF6B6B);
  static const cutColor = Color(0xFFD50000);
  static const crossedColor = Color(0xFF1E88E5);
  static const droneColor = Color(0xFF1565C0);

  void _text(Canvas canvas, String text, Offset at, {Color? color, double size = 11, bool bold = false, TextAlign align = TextAlign.center}) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: TextStyle(color: color ?? (dark ? Colors.white70 : Colors.black54), fontSize: size, fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = align == TextAlign.center ? at.dx - painter.width / 2 : (align == TextAlign.right ? at.dx - painter.width : at.dx);
    painter.paint(canvas, Offset(dx, at.dy - painter.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(scale);
    final pad = _Geometry.pad;
    final cell = _Geometry.cell;
    final cutX = state.cutX.toSet();
    final cutY = state.cutY.toSet();
    // the beam a flying drone crossed last ("X1"): drawn blue
    final crossed = {for (final d in drones) if (d.isFlying && d.lastCrossed != null) d.lastCrossed!};

    // the ground
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(pad, pad, g.groundW, g.groundH), const Radius.circular(6)),
        Paint()..color = dark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7));
    // the cells' outlines (faint)
    final cellLine = Paint()..color = (dark ? Colors.white : Colors.black).withValues(alpha: 0.05)..strokeWidth = 1;
    for (var c = 1; c <= g.cols; c++) {
      canvas.drawLine(Offset(pad + c * cell, pad), Offset(pad + c * cell, pad + g.groundH), cellLine);
    }
    // the cells the lasers cannot place a person in (beyond the last beam): shaded
    final noBeam = Paint()..color = (dark ? Colors.white : Colors.black).withValues(alpha: 0.04);
    final lastCol = g.flipX ? 0.0 : g.cols.toDouble();
    final lastRow = g.flipY ? 0.0 : g.rows.toDouble();
    canvas.drawRect(Rect.fromLTWH(pad + lastCol * cell, pad, cell, g.groundH), noBeam);
    canvas.drawRect(Rect.fromLTWH(pad, pad + lastRow * cell, g.groundW, cell), noBeam);

    // the drone's home: cell (0,0)
    final homeX = pad + g.cellX(0) * cell;
    final homeY = pad + g.cellY(0) * cell;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(homeX + 3, homeY + 3, cell - 6, cell - 6), const Radius.circular(6)),
        Paint()..color = const Color(0x332E7D32));
    _text(canvas, 'HOME 0,0', Offset(homeX + cell / 2, homeY + 13), color: const Color(0xFF2E7D32), size: 9, bold: true);

    // X beams: top edge down
    for (var i = 0; i < g.cols; i++) {
      final n = g.beamX(i);
      final color = cutX.contains(n) ? cutColor : (crossed.contains('X$n') ? crossedColor : beamColor);
      canvas.drawLine(Offset(g.bx(i), pad - 10), Offset(g.bx(i), pad + g.groundH + 10),
          Paint()..color = color..strokeWidth = cutX.contains(n) ? 3.5 : 2);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(g.bx(i), pad - 16), width: 12, height: 12), const Radius.circular(2)),
          Paint()..color = const Color(0xFF424242));
      canvas.drawCircle(Offset(g.bx(i), pad + g.groundH + 16), 6, Paint()..color = cutX.contains(n) ? cutColor : const Color(0xFF9E9E9E));
      _text(canvas, 'x$n', Offset(g.bx(i), pad - 32), bold: true);
    }
    // Y beams: left edge to the right
    for (var j = 0; j < g.rows; j++) {
      final n = g.beamY(j);
      final color = cutY.contains(n) ? cutColor : (crossed.contains('Y$n') ? crossedColor : beamColor);
      canvas.drawLine(Offset(pad - 10, g.by(j)), Offset(pad + g.groundW + 10, g.by(j)),
          Paint()..color = color..strokeWidth = cutY.contains(n) ? 3.5 : 2);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(pad - 16, g.by(j)), width: 12, height: 12), const Radius.circular(2)),
          Paint()..color = const Color(0xFF424242));
      canvas.drawCircle(Offset(pad + g.groundW + 16, g.by(j)), 6, Paint()..color = cutY.contains(n) ? cutColor : const Color(0xFF9E9E9E));
      _text(canvas, 'y$n', Offset(pad - 30, g.by(j)), bold: true, align: TextAlign.right);
    }
    // beam crossings: small dots
    final dot = Paint()..color = beamColor.withValues(alpha: 0.7);
    for (var i = 0; i < g.cols; i++) {
      for (var j = 0; j < g.rows; j++) {
        canvas.drawCircle(Offset(g.bx(i), g.by(j)), 3, dot);
      }
    }

    // someone found: a red dot in the middle of their cell
    for (final p in state.points) {
      final c = Offset(pad + (g.cellX(p.x.toDouble()) + 0.5) * cell, pad + (g.cellY(p.y.toDouble()) + 0.5) * cell);
      canvas.drawCircle(c, 17, Paint()..color = cutColor.withValues(alpha: 0.2));
      canvas.drawCircle(c, 10, Paint()..color = cutColor);
      _text(canvas, '(${p.x},${p.y})', c.translate(0, -24), color: cutColor, bold: true);
    }

    // drones: in the middle of their cell; a dashed-looking box around the cell they fly to
    for (final d in drones) {
      if (d.status == 'Navigating' && d.targetX != null && d.targetY != null) {
        final r = Rect.fromLTWH(pad + g.cellX(d.targetX!.toDouble()) * cell + 4, pad + g.cellY(d.targetY!.toDouble()) * cell + 4, cell - 8, cell - 8);
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)),
            Paint()..color = droneColor..style = PaintingStyle.stroke..strokeWidth = 2);
      }
      final c = Offset(pad + (g.cellX(d.x) + 0.5) * cell, pad + (g.cellY(d.y) + 0.5) * cell);
      final arm = Paint()..color = droneColor..strokeWidth = 2.5;
      canvas.drawLine(c.translate(-9, -9), c.translate(9, 9), arm);
      canvas.drawLine(c.translate(9, -9), c.translate(-9, 9), arm);
      final rotor = Paint()..color = droneColor.withValues(alpha: d.status == 'Idle' ? 0.45 : 0.8);
      for (final o in const [Offset(-9, -9), Offset(9, -9), Offset(-9, 9), Offset(9, 9)]) {
        canvas.drawCircle(c + o, 6, rotor);
      }
      canvas.drawCircle(c, 5, Paint()..color = droneColor);
      _text(canvas, d.name, c.translate(0, 27), color: droneColor, size: 10, bold: true);
    }
  }

  LaserState get state => g.state;

  @override
  bool shouldRepaint(covariant _LaserPainter old) => old.g.state != g.state || old.drones != drones || old.scale != scale || old.dark != dark;
}
