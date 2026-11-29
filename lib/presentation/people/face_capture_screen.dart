import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/face_capture.dart';
import 'face_capture_model.dart';

// Full-screen face capture: the front camera, a box round the face and the instruction to follow. It finishes by
// itself and returns the chosen pictures (List<Uint8List>).
class FaceCaptureScreen extends StatefulWidget {
  const FaceCaptureScreen({super.key, required this.check});
  final Future<FaceCheck> Function(Uint8List jpeg) check;

  @override
  State<FaceCaptureScreen> createState() => _FaceCaptureScreenState();
}

class _FaceCaptureScreenState extends State<FaceCaptureScreen> {
  CameraController? _camera;
  String? _problem;
  late final FaceCaptureModel _model = FaceCaptureModel(nextPicture: _takePicture, check: widget.check);

  @override
  void initState() {
    super.initState();
    _model.addListener(_onModel);
    _prepare();
  }

  @override
  void dispose() {
    _model.dispose();
    _camera?.dispose();
    super.dispose();
  }

  void _onModel() {
    if (_model.state == FaceCaptureState.finished && mounted) Navigator.pop<List<Uint8List>>(context, _model.pictures);
  }

  Future<void> _prepare() async {
    try {
      final front = (await availableCameras()).where((c) => c.lensDirection == CameraLensDirection.front).firstOrNull;
      if (front == null) return setState(() => _problem = 'No front camera is available on this device.');
      final controller = CameraController(front, ResolutionPreset.medium, enableAudio: false);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      try {
        await controller.setFlashMode(FlashMode.off);
      } catch (_) {} // a camera with no flash
      setState(() => _camera = controller);
    } on CameraException catch (e) {
      if (mounted) {
        setState(() => _problem = e.code.startsWith('CameraAccessDenied')
            ? 'Camera access is turned off. Allow it in the phone Settings to enroll a face.'
            : 'The camera could not start (${e.code}).');
      }
    } catch (_) {
      if (mounted) setState(() => _problem = 'The camera could not start.');
    }
  }

  Future<Uint8List?> _takePicture() async {
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) return null;
    final file = await camera.takePicture();
    final bytes = await file.readAsBytes();
    File(file.path).delete().ignore(); // a face picture: do not leave it on the phone
    return bytes;
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    // The preview is shown upright: its size is reported sideways (landscape).
    final size = camera?.value.previewSize;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: FaceCapturePanel(
          model: _model,
          problem: _problem,
          cameraReady: camera != null,
          ratio: size == null ? 3 / 4 : size.height / size.width,
          picture: camera == null ? const Center(child: CircularProgressIndicator(color: Colors.white54)) : CameraPreview(camera),
          onCancel: () {
            _model.cancel();
            Navigator.pop(context);
          },
        ),
      ),
    );
  }
}

// Everything on the capture screen. The picture is passed in, so the screen can be shown with a test picture.
class FaceCapturePanel extends StatelessWidget {
  const FaceCapturePanel({super.key, required this.model, required this.picture, required this.onCancel, this.problem, this.cameraReady = true, this.ratio = 3 / 4});
  final FaceCaptureModel model;
  final Widget picture;
  final VoidCallback onCancel;
  final String? problem;
  final bool cameraReady;
  final double ratio;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final capturing = model.state == FaceCaptureState.capturing;
          final look = model.look;
          // Only what needs fixing is said; a good picture shows nothing.
          final hint = !capturing
              ? 'Stand where your face fills a good part of the picture, in good light. Then follow the instructions and move your head slowly.'
              : (look == null ? 'Looking for your face...' : (look.ok ? '' : look.message));
          final error = problem ?? model.failure;
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Align(alignment: Alignment.centerLeft, child: TextButton(key: const Key('face-cancel'), onPressed: onCancel, child: const Text('Cancel', style: TextStyle(color: Colors.white, fontSize: 16)))),
              SizedBox(
                height: 60,
                child: Center(
                  child: Text(capturing ? model.instruction : 'Face the camera',
                      key: const Key('face-instruction'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                ),
              ),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: ratio,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(fit: StackFit.expand, children: [
                        picture,
                        if (capturing && look?.box?.length == 4) _FaceBox(look: look!),
                      ]),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (capturing) LinearProgressIndicator(value: model.progress.clamp(0, 1), minHeight: 6, color: context.colors.success, backgroundColor: Colors.white24),
              SizedBox(height: 48, child: Center(child: Text(hint, key: const Key('face-hint'), textAlign: TextAlign.center, style: TextStyle(color: context.colors.warning, fontSize: 13)))),
              if (error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(error, textAlign: TextAlign.center, style: TextStyle(color: context.colors.danger))),
              if (problem == null && !capturing && cameraReady)
                SizedBox(width: double.infinity, child: PrimaryButton(title: model.failure == null ? 'Start' : 'Try Again', onPressed: model.start)),
            ]),
          );
        },
      );
}

// The front camera's preview is a mirror, but the pictures sent are not: the box is flipped to match.
class _FaceBox extends StatelessWidget {
  const _FaceBox({required this.look});
  final FaceCheck look;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, size) {
        final box = look.box!;
        return Stack(children: [
          Positioned(
            left: (1 - box[2]) * size.maxWidth,
            top: box[1] * size.maxHeight,
            width: (box[2] - box[0]) * size.maxWidth,
            height: (box[3] - box[1]) * size.maxHeight,
            child: Container(
              key: const Key('face-box'),
              decoration: BoxDecoration(border: Border.all(color: look.ok ? context.colors.success : context.colors.danger, width: 3), borderRadius: BorderRadius.circular(6)),
            ),
          ),
        ]);
      });
}
