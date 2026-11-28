import 'package:flutter/material.dart';

import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../session.dart';

// Add a camera: fill the form, test the connection from this phone, then save.
class AddCameraScreen extends StatefulWidget {
  const AddCameraScreen({super.key});

  @override
  State<AddCameraScreen> createState() => _AddCameraScreenState();
}

class _AddCameraScreenState extends State<AddCameraScreen> {
  final _form = CameraForm();
  final _name = TextEditingController();
  final _ip = TextEditingController();
  final _port = TextEditingController(text: '8080');
  final _path = TextEditingController(text: '/video');
  final _rtsp = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();

  Camera? _tested; // the camera that passed the test
  StreamTestResult? _result;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _ip, _port, _path, _rtsp, _user, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed() => setState(() {
        _tested = null; // any edit means the old test no longer counts
        _result = null;
      });

  void _readForm() {
    _form
      ..name = _name.text
      ..ipAddress = _ip.text
      ..port = _port.text
      ..streamPath = _path.text
      ..rtspUrl = _rtsp.text
      ..username = _user.text
      ..password = _pass.text;
  }

  Future<void> _test() async {
    _readForm();
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
      _tested = null;
    });
    final service = Session.container.cameras;
    try {
      final camera = await service.prepare(_form, Session.property!);
      final result = await service.testStream(camera);
      if (mounted) setState(() { _tested = camera; _result = result; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final camera = _tested;
    if (camera == null) return;
    setState(() { _busy = true; _error = null; });
    try {
      await Session.container.cameras.save(camera, Session.property!);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mobile = _form.source == CameraSource.mobileApp;
    return Scaffold(
      appBar: AppBar(title: const Text('Add Camera')),
      body: SafeArea(
        child: ScreenBody(children: [
          const SectionHeader('Camera type'),
          SegmentedButton<CameraSource>(
            key: const Key('camera-source'),
            segments: const [
              ButtonSegment(value: CameraSource.mobileApp, label: Text('Phone')),
              ButtonSegment(value: CameraSource.rtsp, label: Text('RTSP')),
              ButtonSegment(value: CameraSource.onvif, label: Text('ONVIF')),
            ],
            selected: {_form.source},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() {
              _form.source = s.first;
              _port.text = s.first == CameraSource.onvif ? '80' : '8080';
              _changed();
            }),
          ),
          if (mobile) ...[
            const SectionHeader('Phone app'),
            FormCard(children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButton<MobileCameraApp>(
                  isExpanded: true,
                  underline: const SizedBox.shrink(),
                  value: _form.app,
                  items: [for (final a in MobileCameraApp.values) DropdownMenuItem(value: a, child: Text(a.title))],
                  onChanged: (a) => setState(() {
                    _form.app = a!;
                    _port.text = '${a.defaultPort}';
                    _path.text = a.defaultPath;
                    _changed();
                  }),
                ),
              ),
            ]),
            FootnoteText(_form.app.hint),
          ],
          const SectionHeader('Camera'),
          FormCard(children: [
            LabeledFieldRow(label: 'Name', controller: _name, hint: 'Front gate', onChanged: (_) => _changed(), fieldKey: const Key('cam-name')),
            if (_form.source == CameraSource.rtsp)
              LabeledFieldRow(label: 'RTSP URL', controller: _rtsp, hint: 'rtsp://192.168.1.20:554/stream1', keyboard: TextInputType.url, onChanged: (_) => _changed(), fieldKey: const Key('cam-rtsp'))
            else ...[
              LabeledFieldRow(label: 'IP address', controller: _ip, hint: '192.168.1.50', keyboard: TextInputType.number, onChanged: (_) => _changed(), fieldKey: const Key('cam-ip')),
              LabeledFieldRow(label: 'Port', controller: _port, hint: '8080', keyboard: TextInputType.number, onChanged: (_) => _changed(), fieldKey: const Key('cam-port')),
              if (mobile) LabeledFieldRow(label: 'Stream path', controller: _path, hint: '/video', onChanged: (_) => _changed(), fieldKey: const Key('cam-path')),
            ],
            LabeledFieldRow(label: 'Username', controller: _user, hint: 'optional', onChanged: (_) => _changed(), fieldKey: const Key('cam-user')),
            LabeledFieldRow(label: 'Password', controller: _pass, hint: 'optional', obscure: true, onChanged: (_) => _changed(), fieldKey: const Key('cam-pass')),
          ]),
          if (mobile)
            const FootnoteText('Use /video for a picture stream this phone can test, or /h264.sdp so the media server and the detection worker can read the camera (the phone app serves only one kind at a time).'),
          if (_result != null)
            FormCard(children: [
              ValueRow(title: 'Connected', value: '', icon: Icons.check_circle_outline, chevron: false),
              ValueRow(title: 'Picture', value: _result!.resolution, chevron: false),
              ValueRow(title: 'Delay', value: '${_result!.latencyMs} ms', chevron: false),
            ]),
          ErrorText(_error),
          if (_tested == null)
            PrimaryButton(title: 'Test Stream', loading: _busy, onPressed: _test)
          else
            PrimaryButton(title: 'Save Camera', loading: _busy, onPressed: _save),
        ]),
      ),
    );
  }
}
