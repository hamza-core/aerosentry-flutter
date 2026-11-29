import 'dart:typed_data';

import 'errors.dart';
import 'face_capture.dart';
import 'property.dart';

// DOMAIN - authorized people: recognised by face, so they are not treated as intruders.

enum PersonCategory {
  resident('Resident'),
  visitor('Visitor'),
  securityGuard('Guard'), // a face label, not a guard's login
  other('Other');

  const PersonCategory(this.title);
  final String title;
  String get groupTitle => '${title}s';
}

class AuthorizedPerson {
  const AuthorizedPerson({
    required this.id,
    required this.name,
    required this.phone,
    required this.category,
    required this.validUntil,
    required this.note,
    required this.enrolledAt,
    required this.isEnabled,
  });

  final String id;
  final String name;
  final String phone;
  final PersonCategory category;
  final DateTime? validUntil; // the END of the last valid day (the next midnight); null = no expiry
  final String note;
  final DateTime enrolledAt;
  final bool isEnabled;

  String get initials => name.split(' ').where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join().toUpperCase();
  bool get isExpired => validUntil != null && validUntil!.isBefore(DateTime.now());
  bool get isAuthorized => isEnabled && !isExpired;
}

// What the user typed on the Enroll / Edit form.
class PersonForm {
  PersonForm({this.name = '', this.phone = '', this.category = PersonCategory.resident, this.validUntil = '', this.note = ''});
  String name;
  String phone;
  PersonCategory category;
  String validUntil; // "31/12/2026", empty = no expiry
  String note;
}

abstract class PersonRepository {
  Future<List<AuthorizedPerson>> people(Property property);
  // `faces` are the pictures the capture screen chose.
  Future<AuthorizedPerson> enroll(AuthorizedPerson person, List<Uint8List> faces, Property property);
  Future<FaceCheck> checkFace(Uint8List jpeg, Property property); // one live picture, nothing is stored
  Future<AuthorizedPerson> update(AuthorizedPerson person, Property property); // details and access on/off
  Future<void> delete(AuthorizedPerson person, Property property);
}

class PersonService {
  PersonService(this._repository);
  final PersonRepository _repository;

  Future<List<AuthorizedPerson>> people(Property property) => _repository.people(property);

  // "31/12/2026" -> the end of that day, or null for no expiry. Throws a clear message for a bad or past date.
  DateTime? _parseDate(String text) {
    text = text.trim();
    if (text.isEmpty) return null;
    final m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(text);
    const bad = AppException('Enter the date as day/month/year, for example 31/12/2026, or leave it empty.');
    if (m == null) throw bad;
    final d = int.parse(m[1]!), mo = int.parse(m[2]!), y = int.parse(m[3]!);
    final date = DateTime(y, mo, d);
    if (date.day != d || date.month != mo) throw bad; // 31/02 and so on
    final endOfDay = DateTime(y, mo, d + 1); // the pass is valid through the end of that day
    if (endOfDay.isBefore(DateTime.now())) throw const AppException('The expiry date must be in the future.');
    return endOfDay;
  }

  AuthorizedPerson _fromForm(PersonForm form, {AuthorizedPerson? existing}) {
    final name = form.name.trim();
    if (name.isEmpty) throw const AppException("Enter the person's name.");
    final phone = form.phone.trim();
    if (phone.isNotEmpty && !RegExp(r'^[0-9+\-() ]+$').hasMatch(phone)) {
      throw const AppException('Enter a valid phone number, or leave it empty.');
    }
    return AuthorizedPerson(
      id: existing?.id ?? '',
      name: name,
      phone: phone,
      category: form.category,
      validUntil: _parseDate(form.validUntil),
      note: form.note.trim(),
      enrolledAt: existing?.enrolledAt ?? DateTime.now(),
      isEnabled: existing?.isEnabled ?? true,
    );
  }

  Future<FaceCheck> checkFace(Uint8List jpeg, Property property) => _repository.checkFace(jpeg, property);

  Future<AuthorizedPerson> enroll(PersonForm form, List<Uint8List> faces, Property property) {
    final person = _fromForm(form);
    if (faces.length < FaceCaptureRules.target) throw const AppException('Capture the face first.');
    return _repository.enroll(person, faces, property);
  }

  Future<AuthorizedPerson> edit(AuthorizedPerson existing, PersonForm form, Property property) =>
      _repository.update(_fromForm(form, existing: existing), property);

  Future<AuthorizedPerson> setEnabled(bool enabled, AuthorizedPerson person, Property property) => _repository.update(
        AuthorizedPerson(
          id: person.id, name: person.name, phone: person.phone, category: person.category, validUntil: person.validUntil,
          note: person.note, enrolledAt: person.enrolledAt, isEnabled: enabled,
        ),
        property,
      );

  Future<void> delete(AuthorizedPerson person, Property property) => _repository.delete(person, property);
}
