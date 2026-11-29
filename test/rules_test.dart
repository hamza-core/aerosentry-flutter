// The rules on their own (no server needed):  flutter test test/rules_test.dart
import 'dart:typed_data';

import 'package:aerosentry/data/alarm_sound.dart';
import 'package:aerosentry/data/media_server_address.dart';
import 'package:aerosentry/domain/alert_watcher.dart';
import 'package:aerosentry/domain/face_capture.dart';
import 'package:aerosentry/domain/incident.dart';
import 'package:aerosentry/domain/perimeter.dart';
import 'package:aerosentry/domain/setup.dart';
import 'package:aerosentry/domain/wall_drawing.dart';
import 'package:aerosentry/presentation/incidents/incident_alarm.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSound implements AlarmSound {
  int starts = 0;
  @override
  bool isPlaying = false;
  @override
  Future<void> start() async { starts++; isPlaying = true; }
  @override
  Future<void> stop() async => isPlaying = false;
}

Incident incident(String id, {IncidentStage stage = IncidentStage.detected, String? takenBy}) => Incident(
    id: id, wallId: 'w', wallName: 'Wall', cellLabel: 'A1', cameraName: 'c', confidence: 90, route: const [], stage: stage, startedAt: DateTime(2026), acknowledgedBy: takenBy);

NormalizedPoint pt(double x, double y) => NormalizedPoint(x, y);

void main() {
  group('wall drawing', () {
    test('two points per edge are needed, top first', () {
      var d = const WallDrawing().tap(pt(0.9, 0.3));
      expect([d.canFinishTop, d.finishTop().current], [false, WallEdge.top]);
      d = d.tap(pt(0.1, 0.3)).finishTop();
      expect([d.current, d.isReady, d.annotation(640, 480)], [WallEdge.bottom, false, null]);
      d = d.tap(pt(0.1, 0.8)).tap(pt(0.9, 0.8));
      final a = d.annotation(640, 480)!;
      expect(a.top, [pt(0.1, 0.3), pt(0.9, 0.3)]); // a 2-point edge is stored left to right
    });
    test('a longer edge keeps the tapping order; drag, undo, 100 at most', () {
      var d = const WallDrawing().tap(pt(0.9, 0.3)).tap(pt(0.5, 0.2)).tap(pt(0.1, 0.3));
      d = d.finishTop().tap(pt(0.1, 0.8)).tap(pt(0.9, 0.8)).move(WallEdge.top, 1, pt(0.5, 0.25));
      expect(d.annotation(640, 480)!.top, [pt(0.9, 0.3), pt(0.5, 0.25), pt(0.1, 0.3)]);
      d = d.undo().undo();
      expect([d.bottom.length, d.undo().current], [0, WallEdge.top]);
      var many = const WallDrawing();
      for (var i = 0; i < 130; i++) {
        many = many.tap(pt(i / 200, 0.3));
      }
      expect(many.top.length, 100);
    });
    test('the outline goes along the top and back along the bottom, whichever way the bottom was tapped', () {
      final top = [pt(0.1, 0.3), pt(0.9, 0.3)];
      final want = [...top, pt(0.9, 0.8), pt(0.1, 0.8)];
      expect(WallDrawing.outline(top, [pt(0.1, 0.8), pt(0.9, 0.8)]), want);
      expect(WallDrawing.outline(top, [pt(0.9, 0.8), pt(0.1, 0.8)]), want);
    });
  });

  test('setup: only the drone is optional', () {
    const nothing = SetupStatus();
    expect([nothing.totalCount, nothing.missingForResponse], [5, ['camera sources', 'wall calibration', 'laser grid', 'laser-grid mapping']]);
    const ready = SetupStatus(cameraCount: 1, wallsCalibrated: true, laserGridCount: 1, mappingDone: true, automaticResponseOn: true);
    expect([ready.isComplete, ready.doneCount, ready.valueText(SetupStep.drone)], [true, 5, 'Optional · not connected']);
  });

  test('face capture: five instructions, the 30 sharpest in time order, when it ends', () {
    final seen = <String>[];
    for (var i = 0; i < 45; i++) {
      final text = FaceCaptureRules.instruction(i / 45);
      if (seen.isEmpty || seen.last != text) seen.add(text);
    }
    expect(seen, FaceCaptureRules.instructions);
    final best = FaceCaptureRules.sharpest([for (var i = 0; i < 45; i++) CapturedFace(Uint8List(0), ((i * 37) % 45).toDouble(), i)]);
    expect([best.length, best.map((f) => f.sharpness).reduce((a, b) => a < b ? a : b)], [30, 15]);
    expect(best.map((f) => f.order).toList(), [...best.map((f) => f.order)]..sort());
    const quiet = Duration(seconds: 13);
    expect([FaceCaptureRules.isFinished(45, Duration.zero), FaceCaptureRules.isFinished(31, quiet), FaceCaptureRules.isFinished(31, Duration.zero), FaceCaptureRules.isFinished(29, quiet)],
        [true, true, false, false]);
  });

  test('media server address: localhost becomes the server the app talks to', () {
    const playback = 'http://localhost:8888/cam-1/index.m3u8';
    const server = 'http://10.0.2.2:5078';
    expect(MediaServerAddress.lowDelay(playback, server).toString(), 'http://10.0.2.2:8889/cam-1/whep');
    expect(MediaServerAddress.reachable(playback, server).toString(), 'http://10.0.2.2:8888/cam-1/index.m3u8');
    expect(MediaServerAddress.reachable('http://10.0.0.5:8888/x', server)!.host, '10.0.0.5');
  });

  test('the siren is a one-second WAV file', () {
    final wav = SirenSound.siren();
    expect([String.fromCharCodes(wav.sublist(0, 4)), String.fromCharCodes(wav.sublist(8, 12)), wav.length], ['RIFF', 'WAVE', 44 + 22050 * 2]);
  });

  group('alarm', () {
    test('what is there at first stays quiet; a new one rings once', () {
      final watch = AlertWatcher();
      expect(watch.newActive([incident('1')]), isEmpty);
      expect(watch.newActive([incident('2'), incident('1')]).map((i) => i.id), ['2']);
      expect(watch.newActive([incident('2')]), isEmpty);
    });
    test('rings, counts, stops when handled elsewhere or dismissed', () {
      final sound = FakeSound();
      final alarm = IncidentAlarm(sound: sound)..update([]);
      alarm.update([incident('1')]);
      expect([alarm.shown?.id, sound.isPlaying, sound.starts], ['1', true, 1]);
      alarm.update([incident('1')]); // the same list again does not restart the siren
      expect(sound.starts, 1);
      alarm.update([incident('2'), incident('1')]);
      expect([alarm.shown?.id, alarm.more, sound.starts], ['2', 1, 2]);
      alarm.update([incident('2', takenBy: 'Bilal'), incident('1')]);
      expect([alarm.shown?.id, alarm.more, sound.isPlaying, sound.starts], ['1', 0, true, 2]);
      alarm.update([incident('2', takenBy: 'Bilal'), incident('1', stage: IncidentStage.falseAlarm)]);
      expect([alarm.shown, sound.isPlaying], [null, false]);
      alarm.update([incident('3')]);
      alarm.dismiss();
      expect([alarm.shown, sound.isPlaying], [null, false]);
      alarm.close();
      alarm.update([incident('4')]);
      expect([alarm.shown, sound.isPlaying], [null, false]);
    });
  });
}
