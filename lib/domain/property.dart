import 'errors.dart';
import 'user.dart';

// DOMAIN - a property (the site being protected).
class Property {
  const Property({required this.id, required this.name, required this.address, this.latitude, this.longitude});
  final String id;
  final String name;
  final String address; // empty for a guard: the server hides the address from guards
  final double? latitude;
  final double? longitude;

  Property copyWith({String? name, String? address, double? latitude, double? longitude}) => Property(
        id: id,
        name: name ?? this.name,
        address: address ?? this.address,
        latitude: latitude ?? this.latitude,
        longitude: longitude ?? this.longitude,
      );
}

abstract class PropertyRepository {
  Future<Property?> currentProperty(AppUser user); // the selected one
  Future<List<Property>> properties(AppUser user);
  Future<Property> register(Property property, AppUser user); // also selects it
  Future<void> select(Property property, AppUser user);
  Future<Property> update(Property property, AppUser user);
  Future<void> delete(Property property, AppUser user);
}

class PropertyService {
  PropertyService(this._repository);
  final PropertyRepository _repository;

  Future<List<Property>> properties(AppUser user) => _repository.properties(user);
  Future<void> select(Property property, AppUser user) => _repository.select(property, user);

  // Null when the admin has not registered a property yet.
  Future<Property?> currentProperty(AppUser user) => _repository.currentProperty(user);

  // Coordinates arrive as text from the form. The same checks apply when adding and editing.
  Property _validated(String name, String address, String latitude, String longitude) {
    name = name.trim();
    address = address.trim();
    if (name.isEmpty) throw const AppException('Enter a property name.');
    if (address.isEmpty) throw const AppException('Enter the property address.');

    final latText = latitude.trim();
    final lonText = longitude.trim();
    if (latText.isEmpty && lonText.isEmpty) throw const AppException('Enter the location (latitude and longitude).');
    if (latText.isEmpty != lonText.isEmpty) throw const AppException('Enter both latitude and longitude, or leave both empty.');
    final lat = double.tryParse(latText);
    final lon = double.tryParse(lonText);
    if (lat == null || lat < -90 || lat > 90) throw const AppException('Latitude must be a number from -90 to 90.');
    if (lon == null || lon < -180 || lon > 180) throw const AppException('Longitude must be a number from -180 to 180.');
    return Property(id: '', name: name, address: address, latitude: lat, longitude: lon);
  }

  Future<Property> register(String name, String address, String latitude, String longitude, AppUser user) =>
      _repository.register(_validated(name, address, latitude, longitude), user);

  Future<Property> update(Property property, String name, String address, String latitude, String longitude, AppUser user) async {
    final edited = _validated(name, address, latitude, longitude);
    return _repository.update(Property(id: property.id, name: edited.name, address: edited.address, latitude: edited.latitude, longitude: edited.longitude), user);
  }

  Future<void> delete(Property property, AppUser user) => _repository.delete(property, user);
}
