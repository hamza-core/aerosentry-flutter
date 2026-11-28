import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/drone.dart';
import '../domain/errors.dart';
import '../domain/property.dart';

// DATA - DEMO drones, kept on this phone. The server's drone functions are not built yet (they answer 501), so there
// is no real drone, no real telemetry and no real battery reading. The preflight check is SIMULATED, as in the iOS
// app: a telemetry host that ends in .99 "cannot be reached"; every other address "connects" with 92% battery.
// When the server has drones, only this class is replaced.
class LocalDroneRepository implements DroneRepository {
  String _key(Property p) => 'drones.${p.id}';

  @override
  Future<List<Drone>> drones(Property property) async {
    final text = (await SharedPreferences.getInstance()).getString(_key(property));
    if (text == null) return [];
    return [for (final j in jsonDecode(text) as List) Drone.fromJson(j as Map<String, dynamic>)];
  }

  @override
  Future<DroneCheck> check(Drone drone) async {
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    final host = drone.telemetryAddress.split(':').first;
    if (host.endsWith('.99')) throw AppException('The app could not reach the drone at ${drone.telemetryAddress}.');
    return const DroneCheck(batteryPercent: 92, cameraWorks: true, gridOnline: true);
  }

  @override
  Future<Drone> save(Drone drone, Property property) async {
    final list = await drones(property);
    final saved = drone.id.isEmpty ? drone.copyWith(id: DateTime.now().microsecondsSinceEpoch.toString()) : drone;
    final i = list.indexWhere((d) => d.id == saved.id);
    i >= 0 ? list[i] = saved : list.add(saved);
    await _write(property, list);
    return saved;
  }

  @override
  Future<void> delete(Drone drone, Property property) async {
    final list = await drones(property);
    await _write(property, list.where((d) => d.id != drone.id).toList());
  }

  Future<void> _write(Property property, List<Drone> list) async =>
      (await SharedPreferences.getInstance()).setString(_key(property), jsonEncode([for (final d in list) d.toJson()]));
}
