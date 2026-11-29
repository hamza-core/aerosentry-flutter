import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../perimeter/wall_screens.dart';
import '../session.dart';
import 'live_video.dart';

// Adding a camera, in the same steps as the iOS app:
//   choose source -> form -> stream test -> camera saved.
// Each step returns how the flow ended to the one before it: 'done', or 'wall' (go on to create a wall). Going back
// returns nothing, so the person stays on the earlier step.

// Starts the flow, refreshes the lists, and opens "Create Wall" when that was chosen at the end.
Future<void> openAddCamera(BuildContext context, Future<void> Function() onReload) async {
  final navigator = Navigator.of(context);
  final result = await navigator.push<String>(MaterialPageRoute(builder: (_) => const AddCameraScreen()));
  await onReload();
  if (result != 'wall') return;
  final cameras = await Session.container.cameras.cameras(Session.property!);
  final walls = await Session.container.perimeter.walls(Session.property!);
  await navigator.push<void>(MaterialPageRoute(builder: (_) => CreateWallScreen(cameras: cameras, existing: walls)));
  await onReload();
}

// Step 1: a phone, or CCTV?
class AddCameraScreen extends StatelessWidget {
  const AddCameraScreen({super.key});

  Future<void> _choose(BuildContext context, CameraSource source) async {
    final result = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => CameraFormScreen(source: source)));
    if (result != null && context.mounted) Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Add Camera')),
        body: SafeArea(
          child: ScreenBody(children: [
            const SectionHeader('Choose source'),
            FormCard(children: [
              TwoLineRow(title: 'Mobile camera', subtitle: 'Phone streaming over Wi-Fi', chevron: true, onTap: () => _choose(context, CameraSource.mobileApp)),
              TwoLineRow(title: 'CCTV / NVR / IP camera', subtitle: 'Discover or enter stream details', chevron: true, onTap: () => _choose(context, CameraSource.onvif)),
            ]),
            const FootnoteText('Both source types converge into the same stream test and camera list.'),
          ]),
        ),
      );
}

// Step 2: the details.
class CameraFormScreen extends StatefulWidget {
  const CameraFormScreen({super.key, required this.source});
  final CameraSource source; // mobileApp, or onvif for the CCTV form (which can switch to RTSP)

  @override
  State<CameraFormScreen> createState() => _CameraFormScreenState();
}

class _CameraFormScreenState extends State<CameraFormScreen> {
  late final CameraForm _form = CameraForm()..source = widget.source;
  final _name = TextEditingController();
  final _ip = TextEditingController();
  late final _port = TextEditingController(text: widget.source == CameraSource.mobileApp ? '${MobileCameraApp.ipWebcam.defaultPort}' : '80');
  final _path = TextEditingController(text: '/video');
  final _rtsp = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  String? _error;

  bool get _mobile => widget.source == CameraSource.mobileApp;

  @override
  void dispose() {
    for (final c in [_name, _ip, _port, _path, _rtsp, _user, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    _form
      ..name = _name.text
      ..ipAddress = _ip.text
      ..port = _port.text
      ..streamPath = _path.text
      ..rtspUrl = _rtsp.text
      ..username = _user.text
      ..password = _pass.text;
    setState(() { _busy = true; _error = null; });
    try {
      final camera = await Session.container.cameras.prepare(_form, Session.property!);
      if (!mounted) return;
      setState(() => _busy = false);
      final result = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => StreamTestScreen(camera: camera)));
      if (result != null && mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final onvif = _form.source == CameraSource.onvif;
    return Scaffold(
      appBar: AppBar(title: Text(_mobile ? 'Mobile Camera' : 'CCTV / NVR')),
      body: SafeArea(
        child: ScreenBody(children: [
          if (!_mobile)
            SegmentedButton<CameraSource>(
              key: const Key('camera-source'),
              segments: const [ButtonSegment(value: CameraSource.onvif, label: Text('ONVIF')), ButtonSegment(value: CameraSource.rtsp, label: Text('RTSP URL'))],
              selected: {_form.source},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() { _form.source = s.first; _error = null; }),
            ),
          if (_mobile) ...[
            const SectionHeader('Camera app'),
            FormCard(children: [
              ListTile(
                title: const Text('App'),
                trailing: DropdownButton<MobileCameraApp>(
                  underline: const SizedBox.shrink(),
                  value: _form.app,
                  items: [for (final a in MobileCameraApp.values) DropdownMenuItem(value: a, child: Text(a.title))],
                  onChanged: (a) => setState(() {
                    _form.app = a!;
                    _port.text = '${a.defaultPort}';
                    _path.text = a.defaultPath;
                  }),
                ),
              ),
            ]),
            FootnoteText(_form.app.hint),
            const SectionHeader('Device'),
            FormCard(children: [
              LabeledFieldRow(label: 'Name', controller: _name, hint: 'Parking Wall - Mobile 01', fieldKey: const Key('cam-name')),
              LabeledFieldRow(label: 'IP address', controller: _ip, hint: '192.168.1.50', keyboard: TextInputType.number, onChanged: (_) => setState(() {}), fieldKey: const Key('cam-ip')),
              LabeledFieldRow(label: 'Port', controller: _port, hint: '${_form.app.defaultPort}', keyboard: TextInputType.number, onChanged: (_) => setState(() {}), fieldKey: const Key('cam-port')),
              LabeledFieldRow(label: 'Stream path', controller: _path, hint: '/video', onChanged: (_) => setState(() {}), fieldKey: const Key('cam-path')),
            ]),
            FootnoteText('Stream URL: http://${_ip.text.isEmpty ? '192.168.1.50' : _ip.text}:${_port.text.isEmpty ? '8080' : _port.text}${_path.text}'),
            const FootnoteText('For detection use /h264.sdp, so the media server and the camera worker can read the phone. A phone app serves only one kind of stream at a time.'),
          ] else if (onvif) ...[
            const SectionHeader('ONVIF device'),
            FormCard(children: [
              LabeledFieldRow(label: 'Name', controller: _name, hint: 'Parking Wall - Gate CCTV', fieldKey: const Key('cam-name')),
              LabeledFieldRow(label: 'IP address', controller: _ip, hint: '192.168.1.20', keyboard: TextInputType.number, fieldKey: const Key('cam-ip')),
              LabeledFieldRow(label: 'ONVIF port', controller: _port, hint: '80', keyboard: TextInputType.number, fieldKey: const Key('cam-port')),
              const ValueRow(title: 'Profile', value: 'Main stream', chevron: false),
            ]),
            const FootnoteText('ONVIF discovers the stream address, codec and resolution from the device.'),
          ] else ...[
            const SectionHeader('Device'),
            FormCard(children: [LabeledFieldRow(label: 'Name', controller: _name, hint: 'Parking Wall - Gate CCTV', fieldKey: const Key('cam-name'))]),
            const SectionHeader('Stream URL'),
            FormCard(children: [LabeledFieldRow(label: 'URL', controller: _rtsp, hint: 'rtsp://192.168.1.20:554/stream1', keyboard: TextInputType.url, fieldKey: const Key('cam-rtsp'))]),
            const FootnoteText('Paste the full RTSP address from the camera or NVR.'),
          ],
          ErrorText(_error),
          const SectionHeader('Credentials'),
          FormCard(children: [
            LabeledFieldRow(label: 'Username', controller: _user, hint: onvif ? 'Required' : 'Optional', fieldKey: const Key('cam-user')),
            LabeledFieldRow(label: 'Password', controller: _pass, hint: onvif ? 'Required' : 'Optional', obscure: true, fieldKey: const Key('cam-pass')),
          ]),
          FootnoteText(onvif ? 'Required. ONVIF cameras need a device user.' : 'Optional. Stored on the server; it is never sent back to the apps.'),
          PrimaryButton(title: onvif ? 'Connect Device' : 'Test Stream', loading: _busy, onPressed: _submit),
        ]),
      ),
    );
  }
}

// Step 3: one screen, three states: connecting, success, failed.
class StreamTestScreen extends StatefulWidget {
  const StreamTestScreen({super.key, required this.camera});
  final Camera camera;

  @override
  State<StreamTestScreen> createState() => _StreamTestScreenState();
}

class _StreamTestScreenState extends State<StreamTestScreen> {
  StreamTestResult? _result;
  String? _failure;
  bool _saving = false;
  String? _error;
  int _run = 0; // the answer of an older try is ignored

  @override
  void initState() {
    super.initState();
    _test();
  }

  Future<void> _test() async {
    final mine = ++_run;
    setState(() { _result = null; _failure = null; });
    try {
      final result = await Session.container.cameras.testStream(widget.camera);
      if (mounted && mine == _run) setState(() => _result = result);
    } catch (e) {
      if (mounted && mine == _run) setState(() => _failure = e.toString());
    }
  }

  Future<void> _save() async {
    setState(() { _saving = true; _error = null; });
    try {
      final saved = await Session.container.cameras.save(widget.camera, Session.property!);
      if (!mounted) return;
      final result = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => CameraSavedScreen(name: saved.name)));
      if (mounted) Navigator.pop(context, result ?? 'done');
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = widget.camera;
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Stream Test')),
      body: SafeArea(
        child: ScreenBody(children: [
          if (_failure != null) ...[
            Icon(Icons.wifi_off, size: 48, color: context.colors.danger),
            const Center(child: Text('Camera connection failed', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
            Text(_failure!, textAlign: TextAlign.center, style: TextStyle(color: context.colors.secondaryText)),
            PrimaryButton(title: 'Retry', onPressed: _test),
            SecondaryButton(title: 'Edit Settings', onPressed: () => Navigator.pop(context)),
          ] else if (result == null) ...[
            const SectionHeader('Connecting'),
            FormCard(children: [ValueRow(title: camera.name, chevron: false), ValueRow(title: camera.address, chevron: false)]),
            const Center(child: CircularProgressIndicator()),
            const Center(child: Text('This usually takes a few seconds.')),
          ] else ...[
            const SectionHeader('Connection successful'),
            FormCard(children: [
              ValueRow(title: 'Camera', value: camera.name, chevron: false),
              ValueRow(title: 'Address', value: camera.address, chevron: false),
              ValueRow(title: 'Resolution', value: result.resolution, chevron: false),
              ValueRow(title: 'Latency', value: '${result.latencyMs} ms', chevron: false),
              ValueRow(title: 'Source', value: camera.source.title, chevron: false),
              if (camera.appName != null) ValueRow(title: 'App', value: camera.appName!, chevron: false),
            ]),
            // A camera that is not saved yet has no address on the media server, so only a direct picture can be shown.
            if (camera.source == CameraSource.mobileApp && !camera.usesRtspPath)
              ClipRRect(borderRadius: BorderRadius.circular(AppTheme.radius), child: AspectRatio(aspectRatio: 4 / 3, child: LiveVideo(camera: camera))),
            ErrorText(_error),
            PrimaryButton(title: 'Save Camera', loading: _saving, onPressed: _save),
          ],
        ]),
      ),
    );
  }
}

// The last step.
class CameraSavedScreen extends StatelessWidget {
  const CameraSavedScreen({super.key, required this.name});
  final String name;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false, // the camera is saved: going "back" to the test makes no sense
        child: Scaffold(
          appBar: AppBar(title: const Text('Camera Saved'), automaticallyImplyLeading: false),
          body: SafeArea(
            child: ScreenBody(children: [
              ResultMessage(title: 'Camera saved', message: '$name is live and ready for you to create a wall.'),
              PrimaryButton(title: 'Create Wall', onPressed: () => Navigator.pop(context, 'wall')),
              SecondaryButton(title: 'Done', onPressed: () => Navigator.pop(context, 'done')),
            ]),
          ),
        ),
      );
}
