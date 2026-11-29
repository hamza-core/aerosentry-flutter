// Face capture and authorized people through the app's real code, against the real backend and the real face service:
//   flutter test test/people_flow_test.dart --dart-define=API_BASE=http://127.0.0.1:5078 \
//     --dart-define=FACES_DIR=/folder/with/face_0.jpg ... face_5.jpg   (one person, moved and relit a little)
import 'dart:io';
import 'dart:typed_data';

import 'package:aerosentry/data/api_auth_repository.dart';
import 'package:aerosentry/data/api_person_repository.dart';
import 'package:aerosentry/data/api_property_repository.dart';
import 'package:aerosentry/data/network_layer.dart';
import 'package:aerosentry/domain/auth.dart';
import 'package:aerosentry/domain/errors.dart';
import 'package:aerosentry/domain/face_capture.dart';
import 'package:aerosentry/domain/person.dart';
import 'package:aerosentry/domain/property.dart';
import 'package:aerosentry/presentation/people/face_capture_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const facesDir = String.fromEnvironment('FACES_DIR');

Future<void> expectError(Future<void> Function() work, String text, String what) async {
  try {
    await work();
    fail('$what: expected an error');
  } on AppException catch (e) {
    expect(e.message.toLowerCase(), contains(text.toLowerCase()), reason: what);
  }
}

void main() {
  HttpOverrides.global = null;
  SharedPreferences.setMockInitialValues({});

  test('capture a face, enroll, edit, access on/off, remove', () async {
    final stamp = DateTime.now().millisecondsSinceEpoch % 1000000;
    final auth = AuthService(ApiAuthRepository());
    final properties = PropertyService(ApiPropertyRepository());
    final people = PersonService(ApiPersonRepository());

    final admin = await auth.createAccount('People Admin', 'people$stamp@example.test', 'Passw0rd!x', 'Passw0rd!x');
    final p = await properties.register('Head Office', 'x', '1', '2', admin);

    // ---- the capture, with test pictures in place of the camera and the REAL face service judging them
    final pictures = [for (var i = 0; i < 6; i++) File('$facesDir/face_$i.jpg').readAsBytesSync()];
    var n = 0;
    final model = FaceCaptureModel(nextPicture: () async => pictures[n++ % pictures.length], check: (jpeg) => people.checkFace(jpeg, p));
    final told = <String>[];
    var sawBox = false;
    model.addListener(() {
      if (model.state != FaceCaptureState.capturing) return;
      if (told.isEmpty || told.last != model.instruction) told.add(model.instruction);
      sawBox = sawBox || model.look?.box?.length == 4;
    });
    await model.start();
    expect(model.state, FaceCaptureState.finished);
    expect(model.pictures.length, 30);
    expect(told, FaceCaptureRules.instructions);
    expect(sawBox, true);

    // rules of the app
    final faces = model.pictures;
    await expectError(() async { await people.enroll(PersonForm(name: ''), faces, p); }, "enter the person's name", 'empty name');
    await expectError(() async { await people.enroll(PersonForm(name: 'X', phone: 'abc'), faces, p); }, 'valid phone', 'bad phone');
    await expectError(() async { await people.enroll(PersonForm(name: 'X', validUntil: '31/02/2030'), faces, p); }, 'day/month/year', 'impossible date');
    await expectError(() async { await people.enroll(PersonForm(name: 'X', validUntil: '01/01/2000'), faces, p); }, 'in the future', 'past date');
    await expectError(() async { await people.enroll(PersonForm(name: 'X'), const <Uint8List>[], p); }, 'capture the face', 'no face');

    final alia = await people.enroll(PersonForm(name: 'Alia', category: PersonCategory.securityGuard), faces, p);
    expect(alia.isAuthorized && alia.category == PersonCategory.securityGuard, true);
    expect((await people.people(p)).single.name, 'Alia');
    await expectError(() async { await people.enroll(PersonForm(name: 'Alia again'), faces, p); }, 'already enrolled', 'duplicate face');

    // the four categories, in the words the server uses
    expect(PersonCategory.values.map((c) => c.title), ['Resident', 'Visitor', 'Guard', 'Other']);
    var edited = await people.edit(alia, PersonForm(name: 'Alia B', phone: '+92 300 1234567', category: PersonCategory.other, validUntil: '31/12/2030', note: 'Gate shift'), p);
    expect([edited.name, edited.category, edited.phone, edited.note], ['Alia B', PersonCategory.other, '+92 300 1234567', 'Gate shift']);
    expect(edited.validUntil, DateTime(2031, 1, 1)); // valid through the END of 31/12/2030
    for (final c in [PersonCategory.visitor, PersonCategory.resident]) {
      edited = await people.edit(edited, PersonForm(name: 'Alia B', phone: '+92 300 1234567', category: c, validUntil: '31/12/2030', note: 'Gate shift'), p);
      expect(edited.category, c);
    }
    final off = await people.setEnabled(false, edited, p);
    expect(off.isEnabled == false && off.isAuthorized == false, true);
    final on = await people.setEnabled(true, off, p);
    expect(on.isEnabled && on.name == 'Alia B', true);
    await people.delete(on, p);
    expect(await people.people(p), isEmpty);

    await properties.delete(p, admin);
    await auth.signOut();
    expect(NetworkLayer.instance.serverUrl, isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
