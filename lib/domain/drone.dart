import 'errors.dart';
import 'perimeter.dart';
import 'property.dart';

// DOMAIN - drones (a port of Drone.swift). The server has no drone feature yet, so the drone data lives on this phone
// (see LocalDroneRepository) and the screens say so.

enum DroneState {
  dockedReady('Docked and ready'),
  offline('Offline');

  const DroneState(this.title);
  final String title;
}

class Drone {
  const Drone({
    required this.id,
    required this.name,
    required this.model,
    required this.telemetryAddress,
    required this.laserGridId,
    required this.homeCell,
    required this.batteryPercent,
    this.state = DroneState.dockedReady,
  });

  final String id;
  final String name;
  final String model;
  final String telemetryAddress; // "192.168.1.80:14550"
  final String laserGridId;
  final GridSquare homeCell; // where the drone docks
  final int batteryPercent;
  final DroneState state;

  String get subtitle => 'Battery $batteryPercent% · $model';

  Drone copyWith({String? id, int? batteryPercent}) => Drone(
        id: id ?? this.id, name: name, model: model, telemetryAddress: telemetryAddress, laserGridId: laserGridId,
        homeCell: homeCell, batteryPercent: batteryPercent ?? this.batteryPercent, state: state,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'model': model, 'telemetry': telemetryAddress, 'gridId': laserGridId,
        'row': homeCell.row, 'col': homeCell.column, 'battery': batteryPercent,
      };

  static Drone fromJson(Map<String, dynamic> j) => Drone(
        id: j['id'] as String, name: j['name'] as String, model: j['model'] as String, telemetryAddress: j['telemetry'] as String,
        laserGridId: j['gridId'] as String, homeCell: GridSquare(j['row'] as int, j['col'] as int), batteryPercent: j['battery'] as int,
      );
}

// What the user typed on the Add Drone form.
class DroneForm {
  String? editingId; // set when editing an existing drone
  String name = '';
  String model = '';
  String telemetry = '';
  String? laserGridId;
  GridSquare? homeCell;
}

// The result of "Connect & Test".
class DroneCheck {
  const DroneCheck({required this.batteryPercent, required this.cameraWorks, required this.gridOnline});
  final int batteryPercent;
  final bool cameraWorks;
  final bool gridOnline;

  bool get batteryOk => batteryPercent > 30;
  bool get passed => batteryOk && cameraWorks && gridOnline;
}

abstract class DroneRepository {
  Future<List<Drone>> drones(Property property);
  Future<DroneCheck> check(Drone drone);
  Future<Drone> save(Drone drone, Property property); // empty id = new drone
  Future<void> delete(Drone drone, Property property);
}

class DroneService {
  DroneService(this._repository);
  final DroneRepository _repository;

  Future<List<Drone>> drones(Property property) => _repository.drones(property);

  // Checks the form and returns a drone ready to be tested.
  Future<Drone> prepare(DroneForm form, List<LaserGrid> grids, Property property) async {
    final name = form.name.trim();
    final model = form.model.trim();
    if (name.isEmpty) throw const AppException('Enter a drone name.');
    if (model.isEmpty) throw const AppException('Enter the drone model.');
    final telemetry = form.telemetry.trim();
    final parts = telemetry.split(':');
    final port = parts.length == 2 ? int.tryParse(parts[1]) : null;
    if (parts.length != 2 || parts[0].isEmpty || port == null || port < 1 || port > 65535) {
      throw const AppException('Enter the telemetry address as host:port, for example 192.168.1.80:14550.');
    }
    final grid = grids.where((g) => g.id == form.laserGridId).firstOrNull;
    if (grid == null) throw const AppException('Choose the laser grid the drone navigates with.');
    final home = form.homeCell;
    if (home == null || home.row >= grid.rows || home.column >= grid.columns) {
      throw const AppException('Tap the grid square where the drone is docked.');
    }
    final existing = await _repository.drones(property);
    if (existing.any((d) => d.id != form.editingId && d.name.toLowerCase() == name.toLowerCase())) {
      throw const AppException('A drone with this name already exists. Choose a different name.');
    }
    return Drone(id: form.editingId ?? '', name: name, model: model, telemetryAddress: telemetry, laserGridId: grid.id, homeCell: home, batteryPercent: 0);
  }

  Future<DroneCheck> check(Drone drone) => _repository.check(drone);

  // Saving needs a passed preflight check.
  Future<Drone> save(Drone drone, DroneCheck check, Property property) {
    if (!check.passed) throw const AppException('The preflight check failed. Fix the failing item and test again.');
    return _repository.save(drone.copyWith(batteryPercent: check.batteryPercent), property);
  }

  Future<void> delete(Drone drone, Property property) => _repository.delete(drone, property);
}
