// Drives the REAL app on an Android device against the REAL backend: low-delay video, camera editing, drawing a wall,
// the alarm with real alerts, the incident actions and the face capture screen. A program on the computer watches the
// output: for "NEED ..." lines it makes alerts, and for "SHOT name" takes a screenshot.
//
//   flutter test integration_test/features_test.dart -d <ios simulator> --dart-define=EMAIL=... --dart-define=PASSWORD=...
//     --dart-define=FACES_DIR=...
import 'dart:io';

import 'package:aerosentry/data/alarm_sound.dart';
import 'package:aerosentry/domain/face_capture.dart';
import 'package:aerosentry/presentation/people/face_capture_model.dart';
import 'package:aerosentry/presentation/people/face_capture_screen.dart';
import 'package:aerosentry/presentation/session.dart';
import 'package:aerosentry/main.dart' as app;
import 'package:aerosentry/presentation/cameras/low_delay_video.dart';
import 'package:aerosentry/presentation/incidents/incident_alarm.dart';
import 'package:aerosentry/presentation/incidents/incidents_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const email = String.fromEnvironment('EMAIL');
const password = String.fromEnvironment('PASSWORD');
const facesDir = String.fromEnvironment('FACES_DIR'); // face_0.jpg ... face_5.jpg (readable from a simulator)

void say(String s) => debugPrint('HOST $s');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('the new features', (t) async {
    Future<void> wait(Duration d) async {
      final end = DateTime.now().add(d);
      while (DateTime.now().isBefore(end)) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<bool> until(bool Function() ready, [int seconds = 25]) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (DateTime.now().isBefore(end)) {
        await t.pump(const Duration(milliseconds: 100));
        if (ready()) return true;
      }
      return false;
    }

    Future<void> see(Finder f, String what, [int seconds = 25]) async {
      expect(await until(() => f.evaluate().isNotEmpty, seconds), true, reason: 'waiting for $what');
    }

    // Scroll the list until the thing is built and visible, then tap it.
    Future<void> tap(Finder f, String what) async {
      if (!await until(() => f.evaluate().isNotEmpty, 3)) {
        await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).hitTestable().first);
      }
      await t.ensureVisible(f.first);
      await wait(const Duration(milliseconds: 300));
      await t.tap(f.first);
      await wait(const Duration(milliseconds: 600));
    }

    Future<void> type(Key key, String text) async {
      await see(find.byKey(key), '$key');
      await t.ensureVisible(find.byKey(key));
      await t.enterText(find.byKey(key), text);
      await wait(const Duration(milliseconds: 200));
    }

    // A list only builds what is near the screen: scroll (down, or up with a negative step) until the thing is there.
    Future<void> reveal(Finder f, [double step = 250]) async {
      if (!await until(() => f.evaluate().isNotEmpty, 3)) {
        await t.scrollUntilVisible(f, step, scrollable: find.byType(Scrollable).hitTestable().first);
      }
      await wait(const Duration(milliseconds: 300));
    }

    void ok(String what) => say('ok   $what');
    Finder nav(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

    Future<void> shoot(String name) async {
      await wait(const Duration(seconds: 2));
      say('SHOT $name');
      await wait(const Duration(seconds: 2));
    }

    app.main();
    await wait(const Duration(milliseconds: 700));
    await see(find.text('Starting system'), 'the splash screen', 5);
    await wait(const Duration(seconds: 3));
    await type(const Key('email'), email);
    await type(const Key('password'), password);
    await tap(find.text('Sign In').last, 'Sign In');
    await see(find.text('Login successful'), 'the welcome screen', 40);
    await see(find.byKey(const Key('property-name')), 'the overview', 40);
    await see(find.textContaining('Setup required'), 'the header line', 30);
    await reveal(find.textContaining('of 5 steps complete'));
    await reveal(find.textContaining('Continue: '));
    ok('splash, welcome, and the iOS-style overview with the next setup step');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 900));
    await shoot('overview');

    // ===== add a camera, step by step
    await tap(nav('Cameras'), 'Cameras');
    await tap(find.text('Add'), 'Add');
    await see(find.text('Choose source'.toUpperCase()), 'step 1');
    await tap(find.text('Mobile camera'), 'Mobile camera');
    await type(const Key('cam-name'), 'Gate phone');
    await type(const Key('cam-ip'), '127.0.0.1');
    await type(const Key('cam-port'), '1');
    await type(const Key('cam-path'), '/h264.sdp');
    await tap(find.text('Test Stream'), 'Test Stream');
    await see(find.text('Camera connection failed'), 'the failed test', 30);
    await tap(find.text('Edit Settings'), 'Edit Settings');
    await type(const Key('cam-port'), '8654');
    await tap(find.text('Test Stream'), 'Test Stream');
    await see(find.text('Save Camera'), 'the successful test', 30);
    await shoot('streamtest');
    await tap(find.text('Save Camera'), 'Save Camera');
    await see(find.text('Camera saved'), 'the saved screen', 30);
    await tap(find.text('Done'), 'Done');
    await see(find.byKey(const Key('camera-Gate phone')), 'the new camera in the list', 30);
    ok('add camera: choose source, form, failed test, edit, successful test, saved');

    // ===== low-delay video, measured with the flashing fake phone
    final started = DateTime.now();
    await tap(find.byKey(const Key('camera-Flash phone')), 'the camera');
    final seen = <String>[];
    int? last;
    double? first;
    final end = DateTime.now().add(const Duration(seconds: 45));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 40));
      final web = LowDelayVideo.newest;
      if (web == null) continue;
      try {
        final value = await web.runJavaScriptReturningResult(
            "(()=>{const v=document.getElementById('v');if(!v||!v.videoWidth)return -1;const c=document.createElement('canvas');c.width=c.height=4;const g=c.getContext('2d');g.drawImage(v,0,0,4,4);return g.getImageData(1,1,1,1).data[0]})()");
        final b = (value is num ? value : num.tryParse('$value') ?? -1).toDouble();
        if (b < 0) continue;
        first ??= DateTime.now().difference(started).inMilliseconds / 1000;
        if (b > 70 && b < 180) continue;
        final white = b > 128 ? 1 : 0;
        if (last != null && last != white) seen.add('${(DateTime.now().millisecondsSinceEpoch / 1000).toStringAsFixed(3)}:$white');
        last = white;
      } catch (_) {}
    }
    expect(first, isNotNull, reason: 'the low-delay player showed no video');
    expect(LowDelayVideo.newest, isNotNull, reason: 'it fell back to the delayed player');
    ok('low-delay video plays in the app after ${first!.toStringAsFixed(1)} s and stays on it');
    say('SEEN ${seen.join(' ')}');
    say('SHOT video');
    await wait(const Duration(seconds: 3));

    // ===== edit that camera through the screens
    await tap(find.text('Edit Camera'), 'Edit Camera');
    await type(const Key('edit-name'), 'Flash phone 2');
    await tap(find.text('Save Changes'), 'Save Changes');
    await see(find.text('Flash phone 2'), 'the new name');
    ok('camera edited through the screens');
    await t.pageBack();
    await wait(const Duration(seconds: 1));

    // ===== draw a wall with more than two points per edge
    await tap(nav('Perimeter'), 'Perimeter');
    await tap(find.text('Add Wall'), 'Add Wall');
    await type(const Key('wall-name'), 'Drawn wall');
    await tap(find.byKey(const Key('camera-Still cam')), 'the camera');
    await tap(find.text('Next: Annotate Wall'), 'Next');
    await see(find.byKey(const Key('wall-hint')), 'the camera picture', 40);
    Future<void> point(double x, double y) async {
      final box = t.getRect(find.byType(AspectRatio).hitTestable().first);
      await t.tapAt(Offset(box.left + box.width * x, box.top + box.height * y));
      await wait(const Duration(milliseconds: 300));
    }

    await point(0.1, 0.45);
    await point(0.5, 0.38);
    await point(0.9, 0.45);
    await tap(find.text('Top Edge Done'), 'Top Edge Done');
    await t.scrollUntilVisible(find.byKey(const Key('wall-hint')), -200, scrollable: find.byType(Scrollable).hitTestable().first);
    await point(0.1, 0.8);
    await point(0.5, 0.86);
    await point(0.9, 0.8);
    say('SHOT wall');
    await wait(const Duration(seconds: 3));
    await tap(find.text('Save Wall & Mark Cells'), 'Save');
    await see(find.text('Add Cell'), 'the cell editor', 30);
    say('NEED WALLCHECK');
    ok('wall drawn with three points on each edge and saved');
    await wait(const Duration(seconds: 3));
    await tap(find.text('Add Cell'), 'Add Cell');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 900));
    await wait(const Duration(seconds: 1));
    await point(0.2, 0.5);
    await point(0.2, 0.75);
    await point(0.8, 0.5);
    await point(0.8, 0.75);
    await tap(find.text('Save Cells'), 'Save Cells');
    await see(find.text('Next: Add Laser Grid'), 'the cells summary', 30);
    await shoot('cells');
    await tap(find.text('Next: Add Laser Grid'), 'Next: Add Laser Grid');
    await see(find.text('PHYSICAL SIZE'), 'the grid screen');
    await tap(find.text('Save Grid'), 'Save Grid');
    await tap(find.text('Add Grid'), 'Add Grid');
    await see(find.byKey(const Key('wall-Drawn wall')), 'back on the Perimeter tab', 40);
    ok('cells saved, summary shown, laser grid added with a preview and a confirmation');
    await tap(find.byKey(const Key('wall-Drawn wall')), 'the wall');
    await see(find.text('CONFIGURATION'), 'the wall screen', 30);
    await shoot('walldetail');
    await tap(find.text('Cell links'), 'Cell links');
    await see(find.byKey(const Key('mapping-wall')), 'the mapping screen', 30);
    await tap(find.byKey(const Key('cam-0-2')), 'the camera square');
    await tap(find.textContaining('A1 · '), 'cell A1');
    await tap(find.byKey(const Key('sq-2-0')), 'a laser square');
    await tap(find.text('Save Link'), 'Save Link');
    await wait(const Duration(seconds: 2));
    await shoot('mapping');
    await tap(find.text('Validate Links'), 'Validate Links');
    await reveal(find.text('Valid'));
    await shoot('validation');
    await tap(find.text('Done'), 'Done');
    ok('mapping on one screen with the wall picture, then validation says Valid');
    await t.pageBack();
    await wait(const Duration(seconds: 1));
    await tap(find.text('Check if Ready'), 'Check if Ready');
    await see(find.text('This wall is ready'), 'the server check', 30);
    ok('Check if Ready: the server says the wall is ready');
    await t.pageBack();
    await wait(const Duration(seconds: 2));

    // ===== laser grid: one in use cannot be deleted; a spare one is added, edited and deleted
    await tap(find.byKey(const Key('grid-Laser Grid 1')), 'the grid in use');
    await see(find.text('Edit Laser Grid'), 'the grid editor');
    await reveal(find.textContaining('Used by Drawn wall'));
    expect(find.text('Delete Grid'), findsNothing);
    await t.pageBack();
    await wait(const Duration(seconds: 1));
    await tap(find.text('Add Laser Grid'), 'Add Laser Grid');
    await type(const Key('grid-name'), 'Spare grid');
    await tap(find.text('Save Grid'), 'Save Grid');
    await tap(find.text('Add Grid'), 'Add Grid');
    await wait(const Duration(seconds: 3));
    await tap(find.byKey(const Key('grid-Spare grid')), 'the spare grid');
    await type(const Key('grid-name'), 'Spare renamed');
    await type(const Key('grid-columns'), '40');
    await tap(find.text('Save Changes'), 'Save Changes');
    await wait(const Duration(seconds: 3));
    await tap(find.byKey(const Key('grid-Spare renamed')), 'the renamed grid');
    await reveal(find.text('Delete Grid'));
    await shoot('editgrid');
    await tap(find.text('Delete Grid'), 'Delete Grid');
    await tap(find.text('Delete'), 'confirm');
    await wait(const Duration(seconds: 3));
    expect(find.byKey(const Key('grid-Spare renamed')), findsNothing);
    ok('laser grid: in use cannot be deleted; a spare one is added, edited and deleted');

    // ===== automatic response: asks first, turns on, the overview becomes "armed", turns off
    await tap(find.text('Automatic response'), 'Automatic response');
    await tap(find.text('Activate Automatic Response'), 'Activate');
    await tap(find.text('Activate'), 'confirm');
    expect(await until(() => find.byKey(const Key('response-switch')).evaluate().isNotEmpty && t.widget<SwitchListTile>(find.byKey(const Key('response-switch'))).value, 40), true, reason: 'detection did not turn on');
    await shoot('response');
    await t.pageBack();
    await wait(const Duration(seconds: 1));
    await tap(nav('Overview'), 'Overview');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -300));
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 1500));
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 300));
    await wait(const Duration(seconds: 4));
    await see(find.textContaining('System armed · monitoring'), 'the armed header', 30);
    await reveal(find.text('PROTECTED WALLS'));
    await shoot('armed');
    await reveal(find.text('Automatic response'));
    await tap(find.byKey(const Key('step-automaticResponse')), 'the checklist row');
    await tap(find.byKey(const Key('response-switch')), 'the switch');
    expect(await until(() => !t.widget<SwitchListTile>(find.byKey(const Key('response-switch'))).value, 40), true, reason: 'detection did not turn off');
    await t.pageBack();
    await wait(const Duration(seconds: 2));
    ok('detection: confirm, on (overview shows the armed system), off');

    // ===== settings, a guard, the properties screens
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 2000));
    await wait(const Duration(seconds: 1));
    await tap(find.byKey(const Key('open-settings')), 'Settings');
    await see(find.text('Version 1.0 · Autonomous perimeter response'), 'the settings header');
    await shoot('settings');
    await tap(find.text('Guard Management'), 'Guard Management');
    final guard = 'g${DateTime.now().millisecondsSinceEpoch % 1000000}@example.test';
    await reveal(find.byKey(const Key('guard-name')));
    await type(const Key('guard-name'), 'Bilal Guard');
    await type(const Key('guard-email'), guard);
    await type(const Key('guard-password'), 'Passw0rd!x');
    await tap(find.text('Add Guard'), 'Add Guard');
    await wait(const Duration(seconds: 3));
    await reveal(find.byKey(Key('guard-$guard')), -200);
    await tap(find.byKey(Key('guard-$guard')), 'the guard');
    const access = Key('access-Flutter Yard');
    bool on() => t.widget<SwitchListTile>(find.byKey(access)).value;
    await see(find.byKey(access), 'the property switch', 30);
    expect(on(), true);
    await tap(find.byKey(access), 'remove access');
    expect(await until(() => !on(), 20), true, reason: 'access was not removed');
    await tap(find.byKey(access), 'give access back');
    expect(await until(on, 20), true, reason: 'access was not given back');
    await shoot('guardaccess');
    ok('guard: the properties they may see can be changed');
    await tap(find.text('Suspend guard'), 'Suspend');
    await tap(find.text('Suspend'), 'confirm');
    await see(find.text('Reactivate guard'), 'suspended', 20);
    await shoot('guard');
    await tap(find.text('Remove guard'), 'Remove');
    await tap(find.text('Remove'), 'confirm');
    await wait(const Duration(seconds: 3));
    expect(find.byKey(Key('guard-$guard')), findsNothing);
    ok('guard: added, details, suspended, removed');
    await t.pageBack();
    await wait(const Duration(seconds: 1));
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 2000));
    await tap(find.text('Flutter Yard'), 'the property card');
    await tap(find.text('Edit'), 'Edit');
    await tap(find.byKey(const Key('property-Flutter Yard')), 'the property');
    await reveal(find.text('Delete Property'));
    ok('properties: edit mode opens the property with Save and Delete');
    await t.pageBack();
    await wait(const Duration(seconds: 1));
    await t.pageBack();
    await wait(const Duration(seconds: 1));
    await t.pageBack();
    await wait(const Duration(seconds: 2));

    // ===== the alarm, with Settings covering the main screen
    await tap(nav('Overview'), 'Overview');
    await tap(find.byKey(const Key('open-settings')), 'Settings');
    await wait(const Duration(seconds: 3));
    final banner = find.byKey(const Key('alarm-banner'));
    expect(banner, findsNothing);
    say('NEED ALERT');
    await see(banner, 'the alarm pop-up', 120);
    await wait(const Duration(seconds: 3));
    final siren = IncidentAlarm.current.value!.sound as SirenSound;
    final a = await siren.position();
    await wait(const Duration(milliseconds: 600));
    final b = await siren.position();
    say('siren position $a -> $b');
    expect(siren.isPlaying && a != null && b != null && a != b, true, reason: 'the siren is not playing');
    ok('new alert: pop-up over Settings, and the siren player is running');
    final code = IncidentAlarm.current.value!.shown!.id;
    say('SHOT alarm');
    await wait(const Duration(seconds: 3));

    await tap(find.byKey(const Key('alarm-open')), 'the pop-up');
    await see(find.byType(IncidentDetailScreen), 'the incident', 30);
    expect(find.descendant(of: find.byType(IncidentDetailScreen), matching: find.text(code)), findsWidgets);
    expect(banner, findsNothing);
    expect(siren.isPlaying, false);
    ok('tapping it opens $code and silences the alarm');
    await wait(const Duration(seconds: 4));
    say('SHOT incident');
    await wait(const Duration(seconds: 3));

    // ===== incident actions through the screens
    await tap(find.text('Acknowledge: I Am On It'), 'Acknowledge');
    await wait(const Duration(seconds: 3));
    await reveal(find.text('Acknowledged by'), -250);
    ok('acknowledged on screen');
    await tap(find.text('Authorized person'), 'Authorized person');
    await tap(find.text('Confirm'), 'Confirm');
    await wait(const Duration(seconds: 3));
    await reveal(find.text('Closed by'), -250);
    ok('confirmed as an authorized person on screen');
    await t.pageBack();
    await wait(const Duration(seconds: 2));

    // ===== handled elsewhere, and the X button
    say('NEED ALERT');
    await see(banner, 'a second pop-up', 120);
    await wait(const Duration(seconds: 1));
    say('NEED ACK');
    expect(await until(() => banner.evaluate().isEmpty, 20), true);
    expect(siren.isPlaying, false);
    ok('acknowledged on another device: the alarm stops by itself');
    say('NEED ALERT');
    await see(banner, 'a third pop-up', 120);
    await tap(find.byKey(const Key('alarm-dismiss')), 'X');
    expect(banner, findsNothing);
    expect(siren.isPlaying, false);
    ok('X hides the pop-up and stops the siren');

    // ===== face capture. The simulator has no camera: the screen must say so ...
    await tap(nav('Overview'), 'Overview');
    await tap(find.byKey(const Key('open-settings')), 'Settings');
    await tap(find.text('Authorized People'), 'Authorized People');
    await tap(find.text('Enroll Person'), 'Enroll Person');
    await tap(find.byKey(const Key('capture-face')), 'Capture face');
    await see(find.textContaining('No front camera'), 'the no-camera message', 30);
    expect(find.text('Start'), findsNothing);
    ok('face capture without a camera says so and offers no Start button');
    await tap(find.byKey(const Key('face-cancel')), 'Cancel');

    // ... and the same screen contents run with test pictures in place of the camera, judged by the REAL face service
    final pictures = [for (var i = 0; i < 6; i++) File('$facesDir/face_$i.jpg').readAsBytesSync()];
    var n = 0;
    final model = FaceCaptureModel(
        nextPicture: () async => pictures[n++ % pictures.length],
        check: (jpeg) => Session.container.people.checkFace(jpeg, Session.property!));
    IncidentAlarm.navigator.currentState!.push<void>(MaterialPageRoute(
        builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            body: SafeArea(child: FaceCapturePanel(model: model, ratio: 3 / 4, picture: Image.memory(pictures[0], fit: BoxFit.cover), onCancel: () {})))));
    await see(find.text('Start'), 'the capture screen');
    await tap(find.text('Start'), 'Start');
    final told = <String>[];
    var shot = false;
    final until0 = DateTime.now().add(const Duration(seconds: 120));
    while (model.state == FaceCaptureState.capturing && DateTime.now().isBefore(until0)) {
      await t.pump(const Duration(milliseconds: 100));
      if (model.state != FaceCaptureState.capturing) break;
      final text = (find.byKey(const Key('face-instruction')).evaluate().first.widget as Text).data!;
      if (told.isEmpty || told.last != text) {
        told.add(text);
        for (final bad in ['Captured', 'sharp', '30', '45']) {
          expect(find.textContaining(bad), findsNothing, reason: 'the screen must not show "$bad"');
        }
      }
      if (!shot && model.progress > 0.25 && find.byKey(const Key('face-box')).evaluate().isNotEmpty) {
        shot = true;
        say('SHOT face');
      }
    }
    expect([model.state, model.pictures.length], [FaceCaptureState.finished, 30]);
    expect(told, FaceCaptureRules.instructions);
    expect(shot, true, reason: 'no face box was drawn');
    ok('face capture screen: five instructions, a face box, no numbers; ends with the chosen pictures (real face service)');
    say('DONE');
  }, timeout: const Timeout(Duration(minutes: 12)));
}
