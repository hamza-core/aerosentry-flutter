import 'package:flutter/material.dart';

import '../../core/widgets.dart';
import '../../domain/camera.dart';
import '../session.dart';

// The edit form. The kind of camera cannot be changed; add a new camera for that. Returns the saved camera.
class EditCameraScreen extends StatefulWidget {
  const EditCameraScreen({super.key, required this.camera, required this.usedByWall});
  final Camera camera;
  final bool usedByWall;

  @override
  State<EditCameraScreen> createState() => _EditCameraScreenState();
}

class _EditCameraScreenState extends State<EditCameraScreen> {
  late final CameraForm _form = Session.container.cameras.formFor(widget.camera);
  late final _name = TextEditingController(text: _form.name);
  late final _ip = TextEditingController(text: _form.ipAddress);
  late final _port = TextEditingController(text: _form.port);
  late final _path = TextEditingController(text: _form.streamPath);
  late final _url = TextEditingController(text: _form.rtspUrl);
  late final _username = TextEditingController(text: _form.username);
  final _password = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _ip, _port, _path, _url, _username, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() { _saving = true; _error = null; });
    _form
      ..name = _name.text
      ..ipAddress = _ip.text
      ..port = _port.text
      ..streamPath = _path.text
      ..rtspUrl = _url.text
      ..username = _username.text
      ..password = _password.text;
    try {
      final saved = await Session.container.cameras.update(widget.camera, _form, Session.property!);
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.camera.source;
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Camera')),
      body: SafeArea(
        child: ScreenBody(children: [
          const SectionHeader('Device'),
          FormCard(children: [
            LabeledFieldRow(label: 'Name', controller: _name, fieldKey: const Key('edit-name')),
            if (source != CameraSource.rtsp) ...[
              LabeledFieldRow(label: 'IP address', controller: _ip, fieldKey: const Key('edit-ip')),
              LabeledFieldRow(label: 'Port', controller: _port, keyboard: TextInputType.number, fieldKey: const Key('edit-port')),
            ],
            if (source == CameraSource.mobileApp) LabeledFieldRow(label: 'Stream path', controller: _path, fieldKey: const Key('edit-path')),
            if (source == CameraSource.rtsp) LabeledFieldRow(label: 'URL', controller: _url, keyboard: TextInputType.url, fieldKey: const Key('edit-url')),
          ]),
          if (widget.usedByWall) const FootnoteText('A wall is drawn on this camera\'s picture. If the new address shows a different view, draw the wall and its cells again.'),
          const SectionHeader('Credentials'),
          FormCard(children: [
            LabeledFieldRow(label: 'Username', controller: _username, hint: 'Optional', fieldKey: const Key('edit-username')),
            LabeledFieldRow(label: 'Password', controller: _password, hint: 'Type again if saved', obscure: true, fieldKey: const Key('edit-password')),
          ]),
          const FootnoteText('A saved password is never shown. If this camera has one, type it again when you save.'),
          ErrorText(_error),
          PrimaryButton(title: 'Save Changes', loading: _saving, onPressed: _save),
        ]),
      ),
    );
  }
}
