// Enroll, edit, switch access and remove an authorized person through the app's real data layer, against the real
// backend and the real face service:
//   flutter test test/people_flow_test.dart --dart-define=API_BASE=http://127.0.0.1:5080 \
//     --dart-define=VIDEO=/path/turn.mp4 --dart-define=STILL_VIDEO=/path/still.mp4
import 'dart:io';
import 'dart:typed_data';

import 'package:aerosentry/data/api_auth_repository.dart';
import 'package:aerosentry/data/api_person_repository.dart';
import 'package:aerosentry/data/api_property_repository.dart';
import 'package:aerosentry/domain/auth.dart';
import 'package:aerosentry/domain/errors.dart';
import 'package:aerosentry/domain/person.dart';
import 'package:aerosentry/domain/property.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const videoPath = String.fromEnvironment('VIDEO');
const stillPath = String.fromEnvironment('STILL_VIDEO');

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

  test('enroll, edit, access on/off, remove', () async {
    final stamp = DateTime.now().millisecondsSinceEpoch % 1000000;
    final auth = AuthService(ApiAuthRepository());
    final properties = PropertyService(ApiPropertyRepository());
    final people = PersonService(ApiPersonRepository());

    final admin = await auth.createAccount('People Admin', 'people$stamp@example.test', 'Passw0rd!x', 'Passw0rd!x');
    final p = await properties.register('Head Office', 'x', '1', '2', admin);
    final video = File(videoPath).readAsBytesSync(); // a person turning their head
    final still = File(stillPath).readAsBytesSync(); // a face that never moves

    // rules of the app
    await expectError(() async { await people.enroll(PersonForm(name: ''), video, p); }, "enter the person's name", 'empty name');
    await expectError(() async { await people.enroll(PersonForm(name: 'X', phone: 'abc'), video, p); }, 'valid phone', 'bad phone');
    await expectError(() async { await people.enroll(PersonForm(name: 'X', validUntil: '31/02/2030'), video, p); }, 'day/month/year', 'impossible date');
    await expectError(() async { await people.enroll(PersonForm(name: 'X', validUntil: '01/01/2000'), video, p); }, 'in the future', 'past date');
    await expectError(() async { await people.enroll(PersonForm(name: 'X'), null, p); }, 'liveness', 'no liveness');

    // enrol: the whole video goes to the server, which picks the sharpest frame of each pose and the embeddings
    final alia = await people.enroll(PersonForm(name: 'Alia', category: PersonCategory.resident), video, p);
    expect(alia.id, isNotEmpty);
    expect(alia.isAuthorized && alia.category == PersonCategory.resident && alia.initials == 'A', true);
    expect((await people.people(p)).single.name, 'Alia');

    // the same face again is refused
    await expectError(() async { await people.enroll(PersonForm(name: 'Alia again'), video, p); }, 'already enrolled', 'duplicate face');

    // a face that never turns is refused, and the server says what is missing
    await expectError(() async { await people.enroll(PersonForm(name: 'Photo'), still, p); }, 'turning to both sides', 'face that never moves');
    // something that is not a video is refused
    await expectError(() async { await people.enroll(PersonForm(name: 'Junk'), Uint8List.fromList(List.filled(2000, 7)), p); }, 'video', 'not a video');

    // edit
    final edited = await people.edit(alia, PersonForm(name: 'Alia B', phone: '+92 300 1234567', category: PersonCategory.employee, validUntil: '31/12/2030', note: 'Gate shift'), p);
    expect(edited.name, 'Alia B');
    expect(edited.category, PersonCategory.employee);
    expect(edited.phone, '+92 300 1234567');
    expect(edited.note, 'Gate shift');
    expect(edited.validUntil, DateTime(2031, 1, 1)); // valid through the END of 31/12/2030
    // switch access off and on
    final off = await people.setEnabled(false, edited, p);
    expect(off.isEnabled == false && off.isAuthorized == false, true);
    final on = await people.setEnabled(true, off, p);
    expect(on.isEnabled && on.name == 'Alia B' && on.phone == '+92 300 1234567', true);
    // remove
    await people.delete(on, p);
    expect(await people.people(p), isEmpty);

    await properties.delete(p, admin);
    await auth.signOut();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
