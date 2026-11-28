import 'package:shared_preferences/shared_preferences.dart';

import '../domain/property.dart';
import '../domain/user.dart';
import 'api_errors.dart';
import 'network_layer.dart';

// DATA - the real server for properties. The server already returns only what this person may see: an admin's own
// properties, or the properties a guard is assigned to (with the address hidden, which we show as empty).
// "Which property is selected" is only a screen choice, so it is kept on this phone.
class ApiPropertyRepository implements PropertyRepository {
  final _net = NetworkLayer.instance;

  String _key(AppUser u) => 'selectedProperty.${u.id}';

  @override
  Future<List<Property>> properties(AppUser user) async {
    final list = await guard(() => _net.get('/properties/list')) as List;
    return list.map((e) => _property(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<Property?> currentProperty(AppUser user) async {
    final all = await properties(user);
    final prefs = await SharedPreferences.getInstance();
    final selected = prefs.getString(_key(user));
    for (final p in all) {
      if (p.id == selected) return p;
    }
    return all.isEmpty ? null : all.first;
  }

  @override
  Future<Property> register(Property property, AppUser user) async {
    final json = await guard(() => _net.send('/properties/create', 'POST', body: _body(property))) as Map<String, dynamic>;
    final saved = _property(json);
    (await SharedPreferences.getInstance()).setString(_key(user), saved.id);
    // Keep "a guard works for the administrator": give every existing guard access to the new property.
    // Best effort: the property is already created, so a failure here must not make registration fail.
    try {
      final guards = await _net.get('/guards/list') as List;
      for (final g in guards) {
        await _net.command('/properties/assign-guard', 'PUT', query: {'propertyId': saved.id, 'guardId': (g as Map)['id'] as String});
      }
    } catch (_) {}
    return saved;
  }

  @override
  Future<void> select(Property property, AppUser user) async =>
      (await SharedPreferences.getInstance()).setString(_key(user), property.id);

  // The server REPLACES the whole property on update, and this app has no note field, so we read the current note
  // first and send it back. Otherwise editing the address would erase it.
  @override
  Future<Property> update(Property property, AppUser user) async {
    final current = await guard(() => _net.get('/properties/get', query: {'propertyId': property.id})) as Map<String, dynamic>;
    final body = _body(property)..['note'] = current['note'];
    final json = await guard(() => _net.send('/properties/update', 'PUT', query: {'propertyId': property.id}, body: body)) as Map<String, dynamic>;
    return _property(json);
  }

  @override
  Future<void> delete(Property property, AppUser user) async {
    await guard(() => _net.delete('/properties/delete', query: {'propertyId': property.id}));
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_key(user)) == property.id) await prefs.remove(_key(user));
  }

  Map<String, dynamic> _body(Property p) => {
        'name': p.name,
        'address': p.address,
        if (p.latitude != null) 'latitude': p.latitude,
        if (p.longitude != null) 'longitude': p.longitude,
      };

  static Property _property(Map<String, dynamic> j) => Property(
        id: j['id'] as String,
        name: j['name'] as String,
        address: (j['address'] as String?) ?? '',
        latitude: (j['latitude'] as num?)?.toDouble(),
        longitude: (j['longitude'] as num?)?.toDouble(),
      );
}
