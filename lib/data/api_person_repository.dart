import 'dart:typed_data';

import '../domain/face_capture.dart';
import '../domain/person.dart';
import '../domain/property.dart';
import 'api_errors.dart';
import 'network_layer.dart';

// DATA - authorized people on the real server.
//
// Enrolling uses the same two calls as the web and iOS apps: people/check-frame judges each live picture, and
// people/enroll-captured takes the pictures that were chosen. Removing a person deletes their pictures and face data
// for good.
class ApiPersonRepository implements PersonRepository {
  final _net = NetworkLayer.instance;

  @override
  Future<List<AuthorizedPerson>> people(Property property) async {
    final list = await guard(() => _net.get('/people/list', query: {'propertyId': property.id})) as List;
    return list.map((e) => _person(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<FaceCheck> checkFace(Uint8List jpeg, Property property) async {
    final json = await guard(() => _net.upload('/people/check-frame',
        query: {'propertyId': property.id}, fields: const {}, files: [UploadFile('image', 'frame.jpg', 'image/jpeg', jpeg)])) as Map<String, dynamic>;
    return FaceCheck(
      ok: json['ok'] as bool,
      message: (json['message'] as String?) ?? '',
      box: (json['box'] as List?)?.map((v) => (v as num).toDouble()).toList(),
      sharpness: (json['sharpness'] as num?)?.toDouble() ?? 0,
    );
  }

  @override
  Future<AuthorizedPerson> enroll(AuthorizedPerson person, List<Uint8List> faces, Property property) async {
    final fields = {
      'name': person.name,
      'category': person.category.title,
      if (person.phone.isNotEmpty) 'phone': person.phone,
      if (person.note.isNotEmpty) 'note': person.note,
      if (_day(person.validUntil) != null) 'validUntil': _day(person.validUntil)!,
    };
    final json = await guard(() => _net.upload('/people/enroll-captured', query: {'propertyId': property.id}, fields: fields, files: [
          for (var i = 0; i < faces.length; i++) UploadFile('frames', 'frame${(i + 1).toString().padLeft(2, '0')}.jpg', 'image/jpeg', faces[i]),
        ])) as Map<String, dynamic>;
    return _person(json);
  }

  // Edit: send the details only if they changed, and switch access on or off if that changed.
  @override
  Future<AuthorizedPerson> update(AuthorizedPerson person, Property property) async {
    final q = {'propertyId': property.id, 'personId': person.id};
    var current = await guard(() => _net.get('/people/get', query: q)) as Map<String, dynamic>;
    final details = {
      'name': person.name,
      'phone': person.phone.isEmpty ? null : person.phone,
      'category': person.category.title,
      'validUntil': _day(person.validUntil),
      'note': person.note.isEmpty ? null : person.note,
    };
    final now = {
      'name': current['name'],
      'phone': (current['phone'] as String?)?.isEmpty ?? true ? null : current['phone'],
      'category': current['category'],
      'validUntil': current['validUntil'],
      'note': (current['note'] as String?)?.isEmpty ?? true ? null : current['note'],
    };
    if (details.toString() != now.toString()) {
      current = await guard(() => _net.send('/people/update', 'PUT', query: q, body: details)) as Map<String, dynamic>;
    }
    if (person.isEnabled == (current['accessDisabled'] as bool)) {
      await guard(() => _net.command(person.isEnabled ? '/people/enable-access' : '/people/disable-access', 'POST', query: q));
      current = await guard(() => _net.get('/people/get', query: q)) as Map<String, dynamic>;
    }
    return _person(current);
  }

  @override
  Future<void> delete(AuthorizedPerson person, Property property) =>
      guard(() => _net.delete('/people/delete', query: {'propertyId': property.id, 'personId': person.id}));

  // The app keeps "valid until" as the END of the last day (the next midnight); the server keeps the last day itself.
  static String? _day(DateTime? validUntil) {
    if (validUntil == null) return null;
    final last = DateTime(validUntil.year, validUntil.month, validUntil.day - 1);
    return '${last.year}-${last.month.toString().padLeft(2, '0')}-${last.day.toString().padLeft(2, '0')}';
  }

  static DateTime? _endOfDay(String? text) {
    if (text == null) return null;
    final d = DateTime.tryParse(text);
    return d == null ? null : DateTime(d.year, d.month, d.day + 1);
  }

  static AuthorizedPerson _person(Map<String, dynamic> j) => AuthorizedPerson(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: (j['phone'] as String?) ?? '',
        category: PersonCategory.values.firstWhere((c) => c.title == j['category'], orElse: () => PersonCategory.other),
        validUntil: _endOfDay(j['validUntil'] as String?),
        note: (j['note'] as String?) ?? '',
        enrolledAt: DateTime.tryParse((j['enrolledAtUtc'] as String).replaceFirstMapped(RegExp(r'\.(\d{1,6})\d*'), (m) => '.${m[1]}'))?.toLocal() ?? DateTime.now(),
        isEnabled: !(j['accessDisabled'] as bool),
      );
}
