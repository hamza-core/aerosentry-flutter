import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../../core/theme.dart';

// Low-delay video from the media server. Flutter has no player for it, but the phone's built-in web view can receive
// WebRTC, so a tiny page inside the app does what the web app does (see the web app's network/whep.js). Nothing comes
// from the internet: the page is the text below, and it talks only to the media server on the local network.
//
// It reports back:  "live"      new frames are arriving
//                   "noVideo"   the media server has no video from the camera (it keeps trying)
//                   "unusable"  this way of playing cannot work here: the caller switches to the backup player
class LowDelayVideo extends StatefulWidget {
  const LowDelayVideo({super.key, required this.url, required this.onUnusable});
  final Uri url; // .../cam-<id>/whep
  final VoidCallback onUnusable;

  // The controller of the newest player that is on screen (the tests read the picture through it).
  static WebViewController? newest;

  @override
  State<LowDelayVideo> createState() => _LowDelayVideoState();
}

class _LowDelayVideoState extends State<LowDelayVideo> {
  late final WebViewController _web;
  bool _live = false;
  bool _noVideo = false;

  @override
  void initState() {
    super.initState();
    // iOS must be told to play the video inside the page and to start it without a tap (it is muted).
    final params = Platform.isIOS
        ? WebKitWebViewControllerCreationParams(allowsInlineMediaPlayback: true, mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{})
        : const PlatformWebViewControllerCreationParams();
    _web = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel('video', onMessageReceived: (m) => _event(m.message));
    final platform = _web.platform;
    if (platform is AndroidWebViewController) platform.setMediaPlaybackRequiresUserGesture(false); // the video is muted
    // The page counts as coming from the media server itself, so it may talk to it.
    _web.loadHtmlString(lowDelayPage(widget.url), baseUrl: widget.url.replace(path: '/').toString());
    LowDelayVideo.newest = _web;
  }

  @override
  void dispose() {
    if (LowDelayVideo.newest == _web) LowDelayVideo.newest = null;
    _web.loadRequest(Uri.parse('about:blank')); // leaving the page closes the video connection
    super.dispose();
  }

  void _event(String event) {
    if (!mounted) return;
    if (event == 'live') {
      if (!_live || _noVideo) setState(() { _live = true; _noVideo = false; });
    } else if (event == 'noVideo') {
      setState(() { _live = false; _noVideo = true; });
    } else {
      widget.onUnusable();
    }
  }

  @override
  Widget build(BuildContext context) => Container(
        color: context.colors.videoBase,
        child: Stack(fit: StackFit.expand, children: [
          IgnorePointer(child: WebViewWidget(controller: _web)), // taps go to the screen behind
          if (!_live)
            Container(
              color: context.colors.videoBase,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(12),
              child: _noVideo
                  ? const Text('No video from the camera. Check that its address is right and that it is on. Retrying...',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 12))
                  : const CircularProgressIndicator(color: Colors.white54),
            ),
        ]),
      );
}

String lowDelayPage(Uri url) {
  final quoted = jsonEncode(url.toString()); // written as a JSON string, so no character in it can change the script
  return '''
<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}video{width:100%;height:100%;object-fit:cover}</style>
<video id="v" muted autoplay playsinline></video>
<script>
const URL_ = $quoted, el = document.getElementById('v');
const tell = (m) => window.video.postMessage(m); // "video" is the channel back to the app
let pc = null, answered = false, shown = false, frames = 0, still = 0, retry = null;
function again() { tell('noVideo'); close(); clearTimeout(retry); retry = setTimeout(start, 3000); }
function close() { if (pc) pc.close(); pc = null; el.srcObject = null; }
async function start() {
  close(); answered = false; frames = 0; still = 0;
  if (!window.RTCPeerConnection) return tell('unusable');
  const mine = new RTCPeerConnection(); pc = mine;
  try {
    mine.addTransceiver('video', { direction: 'recvonly' });
    mine.ontrack = (e) => { el.srcObject = e.streams[0]; el.play().catch(() => {}); };
    await mine.setLocalDescription(await mine.createOffer());
    await new Promise((done) => { if (mine.iceGatheringState === 'complete') return done();
      mine.addEventListener('icegatheringstatechange', () => mine.iceGatheringState === 'complete' && done()); setTimeout(done, 1000); });
    const reply = await fetch(URL_, { method: 'POST', headers: { 'Content-Type': 'application/sdp' }, body: mine.localDescription.sdp });
    if (pc !== mine) return;
    if (!reply.ok) { const why = await reply.text(); return /codec/i.test(why) ? tell('unusable') : again(); }
    await mine.setRemoteDescription({ type: 'answer', sdp: await reply.text() });
    answered = true;
  } catch (e) { if (pc === mine) tell('unusable'); }
}
setInterval(async () => {
  if (!pc || !answered) return;
  const current = pc; let decoded = 0;
  (await current.getStats()).forEach((s) => { if (s.type === 'inbound-rtp' && s.kind === 'video') decoded = s.framesDecoded || 0; });
  if (pc !== current) return;
  if (decoded > frames) { frames = decoded; still = 0; shown = true; tell('live'); }
  else if (++still >= 10) { if (!shown && current.connectionState !== 'connected') tell('unusable'); else again(); }
}, 1000);
start();
</script>
''';
}
