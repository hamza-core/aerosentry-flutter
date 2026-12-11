// Where the backend is. By default: this Mac, port 5078.
//
// iOS simulator: it shares the Mac's network, so the Mac is 127.0.0.1.
// Samsung phone on the USB cable: run  06-flutter-app/phone-usb.sh  once; it makes the phone's 127.0.0.1 the Mac's.
// Another address (a phone on Wi-Fi, another computer): flutter run --dart-define=API_BASE=http://192.168.0.20:5078
const String _chosen = String.fromEnvironment('API_BASE');
String _defaultBase() {
  if (_chosen.isNotEmpty) {
    return _chosen;
  }
  return 'http://127.0.0.1:5078';
}

final String apiBase = _defaultBase();
const String apiPrefix = '/api/v1';
