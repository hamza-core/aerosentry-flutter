import '../data/api_auth_repository.dart';
import 'auth/splash_and_welcome.dart' show WelcomeKind;
import '../data/api_camera_repository.dart';
import '../data/api_guard_repository.dart';
import '../data/api_incident_repository.dart';
import '../data/api_perimeter_repository.dart';
import '../data/api_person_repository.dart';
import '../data/api_property_repository.dart';
import '../data/local_drone_repository.dart';
import '../data/api_response_repository.dart';
import '../domain/auth.dart';
import '../domain/camera.dart';
import '../domain/drone.dart';
import '../domain/guard.dart';
import '../domain/incident.dart';
import '../domain/perimeter.dart';
import '../domain/person.dart';
import '../domain/property.dart';
import '../domain/setup.dart';
import '../domain/user.dart';

// The ONE place that decides where data comes from (the same job as AppContainer.swift in the iOS app).
class AppContainer {
  AppContainer({
    required this.auth,
    required this.properties,
    required this.guards,
    required this.cameras,
    required this.perimeter,
    required this.incidents,
    required this.response,
    required this.people,
    required this.drones,
  });

  final AuthService auth;
  final PropertyService properties;
  final GuardService guards;
  final CameraService cameras;
  final PerimeterService perimeter;
  final IncidentService incidents;
  final ResponseService response;
  final PersonService people;
  final DroneService drones;

  factory AppContainer.live() => AppContainer(
        auth: AuthService(ApiAuthRepository()),
        properties: PropertyService(ApiPropertyRepository()),
        guards: GuardService(ApiGuardRepository()),
        cameras: CameraService(ApiCameraRepository()),
        perimeter: PerimeterService(ApiPerimeterRepository()),
        incidents: IncidentService(ApiIncidentRepository()),
        response: ResponseService(ApiResponseRepository()),
        people: PersonService(ApiPersonRepository()),
        drones: DroneService(LocalDroneRepository()),
      );
}

// Who is signed in and which property they are working on. Plain static fields, no framework:
// a screen that changes them calls RootGate.refresh() and the root screen redraws itself with setState.
class Session {
  Session._();

  static AppContainer container = AppContainer.live();
  static AppUser? user;
  static Property? property;
  static String? notice; // shown on the sign-in screen, for example "Your session ended"
  static WelcomeKind? welcome; // the success screen that is waiting to be shown

  static Future<void> signIn(String email, String password, UserRole role) async {
    final signedIn = await container.auth.signIn(email, password, role);
    await _start(signedIn);
    welcome = WelcomeKind.loginSuccessful;
  }

  static Future<void> createAccount(String name, String email, String password, String confirm) async {
    final created = await container.auth.createAccount(name, email, password, confirm);
    await _start(created);
    welcome = WelcomeKind.accountCreated;
  }

  // Look up the property before showing any screen after sign in.
  static Future<void> _start(AppUser signedIn) async {
    try {
      property = await container.properties.currentProperty(signedIn);
    } catch (_) {
      await container.auth.signOut(); // do not stay signed in half-way
      rethrow;
    }
    user = signedIn;
    notice = null;
  }

  static Future<void> registerProperty(String name, String address, String latitude, String longitude) async {
    property = await container.properties.register(name, address, latitude, longitude, user!);
  }

  static Future<void> signOut({String? notice}) async {
    await container.auth.signOut(); // removes the login token
    user = null;
    property = null;
    welcome = null;
    Session.notice = notice;
  }
}
