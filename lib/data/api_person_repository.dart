import 'dart:typed_data';

import '../domain/person.dart';
import '../domain/property.dart';
import 'api_errors.dart';
import 'network_layer.dart';

// DATA - authorized people on the real server.
//
// Enrolling uploads the liveness VIDEO (10 to 20 s) to people/enroll-video. The SERVER does the vision work: it looks
// at about 60 frames, picks the sharpest frame of each head pose (front, left, right, up, down), computes the face
// embeddings and builds the face profile. If the video does not show the head turning both ways, or the face is too
// small or unclear, the server says what to fix. Removing a person deletes their pictures and face data for good.
class ApiPersonRepository implements PersonRepository {
  final _net = NetworkLayer.instance;

  @override
  Future<List<AuthorizedPerson>> people(Property property) async {
    final list = await guard(() => _net.get('/people/list', query: {'propertyId': property.id})) as List;
    return list.map((e) => _person(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<AuthorizedPerson> enroll(AuthorizedPerson person, Uint8List video, Property property) async {
    final fields = {
      'name': person.name,
      'category': person.category.title,
      if (person.phone.isNotEmpty) 'phone': person.phone,
      if (person.note.isNotEmpty) 'note': person.note,
      if (_day(person.validUntil) != null) 'validUntil': _day(person.validUntil)!,
    };
    final json = await guard(() => _net.upload('/people/enroll-video',
        query: {'propertyId': property.id}, fields: fields, files: [UploadFile('video', 'liveness.mp4', 'video/mp4', video)])) as Map<String, dynamic>;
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
        category: PersonCategory.values.firstWhere((c) => c.title == j['category'], orElse: () => PersonCategory.resident),
        validUntil: _endOfDay(j['validUntil'] as String?),
        note: (j['note'] as String?) ?? '',
        enrolledAt: DateTime.tryParse((j['enrolledAtUtc'] as String).replaceFirstMapped(RegExp(r'\.(\d{1,6})\d*'), (m) => '.${m[1]}'))?.toLocal() ?? DateTime.now(),
        isEnabled: !(j['accessDisabled'] as bool),
      );
}
