// Where the backend is.
//
// Android emulator: the Mac is reachable as 10.0.2.2 (the emulator's own "localhost" is the phone itself).
// Real phone: use the Mac's address on the same Wi-Fi, and start the backend on 0.0.0.0:
//   flutter run --dart-define=API_BASE=http://192.168.0.20:5078
const String apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://10.0.2.2:5078');
const String apiPrefix = '/api/v1';
