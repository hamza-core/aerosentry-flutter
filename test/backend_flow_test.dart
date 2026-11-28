// Drives the app's REAL data layer (repositories + services) against the REAL backend, the ML service and a fake
// phone camera. Runs on the Mac:
//   flutter test test/backend_flow_test.dart --dart-define=API_BASE=http://127.0.0.1:5079 \
//     --dart-define=FRAMES_DIR=/path/to/frames
import 'dart:convert';
import 'dart:io';

import 'package:aerosentry/data/alert_live.dart';
import 'package:aerosentry/data/api_auth_repository.dart';
import 'package:aerosentry/data/api_camera_repository.dart';
import 'package:aerosentry/data/api_guard_repository.dart';
import 'package:aerosentry/data/api_incident_repository.dart';
import 'package:aerosentry/data/api_perimeter_repository.dart';
import 'package:aerosentry/data/api_property_repository.dart';
import 'package:aerosentry/data/api_response_repository.dart';
import 'package:aerosentry/data/network_layer.dart';
import 'package:aerosentry/data/token_store.dart';
import 'package:aerosentry/domain/auth.dart';
import 'package:aerosentry/domain/camera.dart';
import 'package:aerosentry/domain/errors.dart';
import 'package:aerosentry/domain/guard.dart';
import 'package:aerosentry/domain/incident.dart';
import 'package:aerosentry/domain/perimeter.dart';
import 'package:aerosentry/domain/property.dart';
import 'package:aerosentry/domain/setup.dart';
import 'package:aerosentry/domain/user.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const framesDir = String.fromEnvironment('FRAMES_DIR');

Future<void> expectError(Future<void> Function() work, String text, String what) async {
  try {
    await work();
    fail('$what: expected an error');
  } on AppException catch (e) {
    expect(e.message.toLowerCase(), contains(text.toLowerCase()), reason: what);
  }
}

void main() {
  // No TestWidgetsFlutterBinding here: it blocks real network calls, and this test is meant to use the network.
  HttpOverrides.global = null;
  SharedPreferences.setMockInitialValues({});

  test('walls, laser grids, routes, alerts pushed live, guard rules', () async {
    final stamp = DateTime.now().millisecondsSinceEpoch % 1000000;
    final adminEmail = 'dart$stamp@example.test', guardEmail = 'dartg$stamp@example.test';
    const pw = 'Passw0rd!x';

    final auth = AuthService(ApiAuthRepository());
    final properties = PropertyService(ApiPropertyRepository());
    final guards = GuardService(ApiGuardRepository());
    final cameras = CameraService(ApiCameraRepository());
    final perimeterRepo = ApiPerimeterRepository();
    final perimeter = PerimeterService(perimeterRepo);
    final incidentRepo = ApiIncidentRepository();
    final incidents = IncidentService(incidentRepo);

    // ---- changes pushed by the server
    var pushes = 0;
    final sub = AlertLive.instance.changes.listen((_) => pushes++);
    Future<bool> waitPush(int above, int seconds) async {
      for (var i = 0; i < seconds * 4; i++) {
        if (pushes > above) return true;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      return pushes > above;
    }

    // ---- account, property, camera
    final admin = await auth.createAccount('Dart Admin', adminEmail, pw, pw);
    expect(admin.role, UserRole.admin);
    final p = await properties.register('Head Office', '12 Test St', '31.5', '74.3', admin);
    final form = CameraForm()..name = 'Gate'..ipAddress = '127.0.0.1'..port = '8091'..streamPath = '/shot.jpg';
    final cam = await cameras.save(await cameras.prepare(form, p), p);
    expect(cam.id, isNotEmpty);

    // ---- the picture the admin draws on
    final shot = await cameras.snapshot(cam, p);
    expect([shot.width, shot.height], [640, 480]);
    expect(shot.jpeg.sublist(0, 2), [0xFF, 0xD8]);

    // ---- wall rules
    const a = WallAnnotation(
        top: [NormalizedPoint(0.1, 0.4), NormalizedPoint(0.9, 0.4)], bottom: [NormalizedPoint(0.1, 0.6), NormalizedPoint(0.9, 0.6)],
        frameWidth: 478, frameHeight: 850);
    await expectError(() => perimeter.createWall('W', cam.id, null, p), 'mark the wall', 'no annotation');
    await expectError(() => perimeter.createWall('W', null, a, p), 'choose a camera', 'no camera');
    var wall = await perimeter.createWall('Wall 1', cam.id, a, p);
    expect(wall.isAnnotated && wall.annotation!.frameWidth == 478, true);
    await expectError(() => perimeter.createWall('wall 1', cam.id, a, p), 'already exists', 'duplicate wall name');

    WallCell cell(String label, double x0, double x1) => WallCell(id: label, label: label, lengthMeters: 10, corners: [NormalizedPoint(x0, 0.5), NormalizedPoint(x0, 0.9), NormalizedPoint(x1, 0.5), NormalizedPoint(x1, 0.9)]);
    wall = await perimeter.saveCells([cell('A1', 0.05, 0.45), cell('A2', 0.55, 0.95)], wall, p);
    expect(wall.cells.map((c) => c.label), ['A1', 'A2']);
    expect(wall.cells[0].corners[1], const NormalizedPoint(0.05, 0.9)); // bottom-left round-trips in the right order
    final grid = await perimeter.createGrid('G1', '5', '4', '2,5', p);
    expect([grid.columns, grid.rows, grid.squareSize], [5, 4, 2.5]);
    await expectError(() => perimeter.createGrid('g1', '5', '4', '2', p), 'already exists', 'duplicate grid');
    wall = await perimeter.assignGrid(grid.id, wall, p);
    expect(wall.isMapped, false);
    wall = await perimeter.saveRoute([const GridSquare(0, 0), const GridSquare(0, 1)], wall.cells[0].id, wall, await perimeter.walls(p), p);
    wall = await perimeter.saveRoute([const GridSquare(0, 2)], wall.cells[1].id, wall, await perimeter.walls(p), p);
    expect(wall.isMapped, true);
    await expectError(() async { await perimeter.saveRoute([const GridSquare(0, 1)], wall.cells[1].id, wall, await perimeter.walls(p), p); }, 'already linked', 'square reuse');
    final status = SetupStatus.of(cameras: await cameras.cameras(p), walls: await perimeter.walls(p), grids: await perimeter.grids(p));
    expect([status.cameraCount, status.wallsCalibrated, status.laserGridCount, status.mappingDone, status.automaticResponseOn], [1, true, 1, true, false]);

    // ---- automatic response = start watching, then a real alarm from the real ML service
    await ApiResponseRepository().setWatching(true, 5, p);
    expect((await perimeter.walls(p)).single.detectionEnabled, true);
    expect(await waitPush(0, 10), true, reason: 'the live connection opened');
    final before = pushes;
    final frames = (jsonDecode(File('$framesDir/index.json').readAsStringSync()) as List).cast<Map<String, dynamic>>();
    var alarm = false;
    for (final f in frames) {
      final bytes = File('$framesDir/f_${f['i'].toString().padLeft(5, '0')}.jpg').readAsBytesSync();
      final ack = await NetworkLayer.instance.upload('/detection/send-frame',
          query: {'propertyId': p.id, 'wallId': wall.id},
          fields: {'frameIndex': '${f['i']}', 'timestampSeconds': '${f['t']}'},
          files: [UploadFile('frame', 'f.jpg', 'image/jpeg', bytes)]) as Map<String, dynamic>;
      if (ack['alarmRaised'] == true) { alarm = true; break; }
    }
    expect(alarm, true, reason: 'the ML service raised an alarm');
    expect(await waitPush(before, 15), true, reason: 'the server PUSHED the alert');
    var list = await incidents.incidents(p);
    expect(list.length, 1);
    final inc = list.single;
    expect(inc.isActive && inc.id.startsWith('INC-') && inc.wallName == 'Wall 1' && ['A1', 'A2'].contains(inc.cellLabel) && inc.confidence > 0, true);
    expect(inc.route, isNotEmpty);
    expect((await incidents.snapshot(inc)).sublist(0, 2), [0xFF, 0xD8]);
    await ApiResponseRepository().setWatching(false, 5, p);
    expect((await perimeter.walls(p)).single.detectionEnabled, false);

    // ---- a guard: reads, cannot escalate, can mark a false alarm
    await guards.add('Bilal Ahmed', guardEmail, pw, admin);
    await auth.signOut();
    expect(TokenStore.token, isNull);
    final guardUser = await auth.signIn(guardEmail, pw, UserRole.guardian);
    expect(guardUser.role, UserRole.guardian);
    list = await incidents.incidents(p);
    expect(list.single.id, inc.id);
    await expectError(() => incidents.close(list.single, IncidentOutcome.escalated, p), 'administrator', 'guard escalate');
    final guardPushes = pushes;
    final closed = await incidents.close(list.single, IncidentOutcome.falseAlarm, p);
    expect(closed.stage, IncidentStage.falseAlarm);
    expect(closed.closedBy, 'Bilal Ahmed');
    expect(closed.events.last.text, contains('false alarm'));
    expect(await waitPush(guardPushes, 10), true, reason: 'the status change was pushed too');
    await expectError(() => incidents.close(closed, IncidentOutcome.resolved, p), 'already closed', 'closing twice');

    // ---- guards cannot change a wall
    await expectError(() => perimeterRepo.saveWall(wall.copy()..name = 'Hack', p), 'permission', 'guard edits a wall');

    // ---- clean up
    await auth.signOut();
    await auth.signIn(adminEmail, pw, UserRole.admin);
    await properties.delete(p, admin);
    await auth.signOut();
    await sub.cancel();
  }, timeout: const Timeout(Duration(minutes: 4)));
}
