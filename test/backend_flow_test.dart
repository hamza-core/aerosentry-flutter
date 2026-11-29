// Drives the app's REAL data layer (repositories + services) against the REAL backend, the ML service and a fake
// phone camera. Runs on the Mac:
//   flutter test test/backend_flow_test.dart --dart-define=API_BASE=http://127.0.0.1:5079 \
//     --dart-define=FRAMES_DIR=/path/to/frames --dart-define=WALL_FILE=/path/to/wall.json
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
const wallFile = String.fromEnvironment('WALL_FILE'); // the wall outline of those frames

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
    // all cells linked, but mapped only once the camera's position is set (the rule of the web and iOS apps)
    expect([wall.areCellsLinked, wall.isMapped], [true, false]);
    expect(SetupStatus.of(cameras: await cameras.cameras(p), walls: await perimeter.walls(p), grids: await perimeter.grids(p)).missingForResponse, ['laser-grid mapping']);
    wall = await perimeter.setCameraSquare(const GridSquare(3, 2), wall, p);
    expect([wall.isMapped, wall.cameraSquare], [true, const GridSquare(3, 2)]);
    final checked = await NetworkLayer.instance.get('/walls/validate', query: {'propertyId': p.id, 'wallId': wall.id}) as Map<String, dynamic>;
    expect([checked['status'], checked['problems']], ['Valid', isEmpty]);
    wall = await perimeter.rename(wall, 'Wall 1', p);
    expect(wall.cameraSquare, const GridSquare(3, 2));
    // a wall outline with many points (as drawn on the web or iOS) is read and kept
    const many = WallAnnotation(
        top: [NormalizedPoint(0.1, 0.4), NormalizedPoint(0.3, 0.38), NormalizedPoint(0.5, 0.42), NormalizedPoint(0.9, 0.4)],
        bottom: [NormalizedPoint(0.9, 0.6), NormalizedPoint(0.5, 0.62), NormalizedPoint(0.1, 0.6)], frameWidth: 478, frameHeight: 850);
    wall = await perimeter.saveAnnotation(many, wall, p);
    expect([wall.isAnnotated, wall.annotation!.top, wall.annotation!.bottom, wall.isMapped], [true, many.top, many.bottom, true]);
    wall = await perimeter.saveAnnotation(a, wall, p);

    // ---- editing and deleting a camera
    var edit = cameras.formFor(cam)..username = 'viewer'..password = 'temp-pass-1'..name = 'Gate 2';
    var camNow = await cameras.update(cam, edit, p);
    expect([camNow.id, camNow.name, camNow.username], [cam.id, 'Gate 2', 'viewer']);
    expect(cameras.formFor(camNow).password, '');
    await expectError(() => cameras.update(camNow, cameras.formFor(camNow)..name = 'X', p), 'type it again', 'empty password box');
    camNow = await cameras.update(camNow, cameras.formFor(camNow)..username = ''..name = 'Gate', p);
    expect([camNow.name, camNow.username], ['Gate', '']);
    await expectError(() => cameras.delete(camNow, p), 'a wall uses this camera', 'delete a used camera');
    final spare = await cameras.save(await cameras.prepare(CameraForm()..name = 'Spare'..ipAddress = '127.0.0.1'..port = '8092', p), p);
    await cameras.delete(spare, p);
    expect((await cameras.cameras(p)).map((c) => c.name), ['Gate']);
    await expectError(() async { await perimeter.saveRoute([const GridSquare(0, 1)], wall.cells[1].id, wall, await perimeter.walls(p), p); }, 'already linked', 'square reuse');
    // ---- the server's wall check, and editing and deleting a laser grid
    final ready = await perimeter.check(wall, p);
    expect([ready.isReady, ready.problems], [true, isEmpty]);
    final spareGrid = await perimeter.createGrid('Spare', '3', '3', '2', p);
    final bigger = await perimeter.updateGrid(spareGrid, 'Spare B', '40', '4', '2,5', p);
    expect([bigger.id, bigger.name, bigger.columns, bigger.rows, bigger.squareSize], [spareGrid.id, 'Spare B', 40, 4, 2.5]);
    await expectError(() => perimeter.updateGrid(bigger, 'g1', '3', '3', '2', p), 'already exists', 'duplicate grid name');
    await expectError(() => perimeter.updateGrid(grid, grid.name, '1', '1', '2', p), 'outside the smaller grid', 'shrinking a used grid');
    await expectError(() => perimeter.deleteGrid(grid, p), 'used by a wall', 'deleting a used grid');
    await perimeter.deleteGrid(bigger, p);
    expect((await perimeter.grids(p)).map((g) => g.name), ['G1']);
    final status = SetupStatus.of(cameras: await cameras.cameras(p), walls: await perimeter.walls(p), grids: await perimeter.grids(p));
    expect([status.cameraCount, status.wallsCalibrated, status.laserGridCount, status.mappingDone, status.automaticResponseOn], [1, true, 1, true, false]);

    // ---- the wall outline that belongs to the recorded frames, with cells over the whole picture (routes are kept)
    final recorded = jsonDecode(File(wallFile).readAsStringSync()) as Map<String, dynamic>;
    List<NormalizedPoint> edge(String key) => [for (final v in recorded[key] as List) NormalizedPoint((v[0] as num).toDouble(), (v[1] as num).toDouble())];
    wall = await perimeter.saveAnnotation(
        WallAnnotation(top: edge('wallTopPoints'), bottom: edge('wallBottomPoints'), frameWidth: recorded['frameWidth'] as int, frameHeight: recorded['frameHeight'] as int), wall, p);
    WallCell half(WallCell old, double x0, double x1) =>
        old.copy()..corners = [NormalizedPoint(x0, 0), NormalizedPoint(x0, 1), NormalizedPoint(x1, 0), NormalizedPoint(x1, 1)];
    wall = await perimeter.saveCells([half(wall.cells[0], 0, 0.5), half(wall.cells[1], 0.5, 1)], wall, p);
    expect(wall.cells.every((c) => c.isLinked), true);

    // ---- automatic response = start watching, then a real alarm from the real ML service
    await ApiResponseRepository().setWatching(true, 50, p);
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
    await ApiResponseRepository().setWatching(false, 50, p);
    expect((await perimeter.walls(p)).single.detectionEnabled, false);

    // ---- acknowledge, then escalate, then close the escalated one
    final mine = await incidents.acknowledge(inc, p, note: '  going to look ');
    expect([mine.isActive, mine.acknowledgedBy, mine.events.last.text.endsWith('acknowledged the alert: going to look')], [true, 'Dart Admin', true]);
    await expectError(() => incidents.acknowledge(mine, p), 'cannot be changed', 'acknowledge twice');
    final up = await incidents.close(mine, IncidentOutcome.escalated, p);
    expect([up.stage, up.isActive, up.allows(IncidentOutcome.resolved), up.allows(IncidentOutcome.falseAlarm)], [IncidentStage.escalated, false, true, false]);
    await expectError(() => incidents.close(up, IncidentOutcome.falseAlarm, p), 'already closed', 'false alarm after escalation');
    final done = await incidents.close(up, IncidentOutcome.resolved, p, note: 'police came');
    expect([done.stage, done.events.last.text.endsWith('closed the incident: police came')], [IncidentStage.resolved, true]);

    // ---- a second alarm, confirmed as an authorized person
    Future<void> alarmAgain() async {
      await NetworkLayer.instance.command('/detection/start', 'POST', query: {'propertyId': p.id, 'wallId': wall.id, 'threshold': '0.5'});
      for (final f in frames) {
        final bytes = File('$framesDir/f_${f['i'].toString().padLeft(5, '0')}.jpg').readAsBytesSync();
        final ack = await NetworkLayer.instance.upload('/detection/send-frame',
            query: {'propertyId': p.id, 'wallId': wall.id},
            fields: {'frameIndex': '${f['i']}', 'timestampSeconds': '${f['t']}'},
            files: [UploadFile('frame', 'f.jpg', 'image/jpeg', bytes)]) as Map<String, dynamic>;
        if (ack['alarmRaised'] == true) break;
      }
      await NetworkLayer.instance.command('/detection/stop', 'POST', query: {'propertyId': p.id, 'wallId': wall.id});
    }

    await alarmAgain();
    final second = (await incidents.incidents(p)).first;
    final confirmed = await incidents.close(second, IncidentOutcome.authorized, p, note: 'Imran, maintenance');
    expect([confirmed.stage, confirmed.stage.title, confirmed.events.last.text.endsWith('confirmed it is an authorized person: Imran, maintenance')],
        [IncidentStage.confirmedAuthorized, 'Authorized person', true]);
    await alarmAgain();

    // ---- a guard: reads, cannot escalate, can mark a false alarm
    final added = await guards.add('Bilal Ahmed', guardEmail, pw, admin);
    Future<List<bool>> allowed() async => [for (final a in await guards.propertyAccess(added.id)) a.isAllowed];
    expect(await allowed(), [true]);
    await guards.setAccess(false, p.id, added.id);
    expect(await allowed(), [false]);
    await guards.setAccess(true, p.id, added.id);
    expect(await allowed(), [true]);
    await auth.signOut();
    expect(TokenStore.token, isNull);
    final guardUser = await auth.signIn(guardEmail, pw, UserRole.guardian);
    expect(guardUser.role, UserRole.guardian);
    list = [(await incidents.incidents(p)).firstWhere((i) => i.isActive)];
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
