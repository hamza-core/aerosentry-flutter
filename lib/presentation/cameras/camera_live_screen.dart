import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/camera.dart';
import 'live_video.dart';

// One camera: its live picture and its details.
class CameraLiveScreen extends StatelessWidget {
  const CameraLiveScreen({super.key, required this.camera});
  final Camera camera;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(camera.name)),
        body: SafeArea(
          child: ScreenBody(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.radius),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: Stack(children: [
                  Positioned.fill(child: LiveVideo(camera: camera)),
                  Positioned(
                    left: 8, top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: context.colors.danger, borderRadius: BorderRadius.circular(4)),
                      child: const Text('LIVE', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ]),
              ),
            ),
            FormCard(children: [
              ValueRow(title: 'Type', value: camera.source.title, chevron: false),
              ValueRow(title: 'Address', value: camera.address, chevron: false),
              ValueRow(title: 'Stream', value: camera.usesRtspPath || camera.playbackUrl.isNotEmpty && camera.source != CameraSource.mobileApp ? 'Media server (HLS)' : 'Direct picture stream', chevron: false),
            ]),
            const FootnoteText('A phone camera app can serve only one kind of stream at a time. A camera saved with /h264.sdp is shown through the media server (the detection worker uses it too). A camera saved with /video is shown directly, and stops while the media server holds the phone.'),
          ]),
        ),
      );
}
