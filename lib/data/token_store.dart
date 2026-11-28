import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// DATA - keeps the login token in Android's encrypted storage (never in plain preferences).
// The token is also held in memory so the network layer can read it without waiting.
class TokenStore {
  static const _storage = FlutterSecureStorage();
  static const _key = 'accessToken';
  static String? _token;

  static String? get token => _token;

  static Future<void> save(String token) async {
    _token = token;
    try {
      await _storage.write(key: _key, value: token);
    } catch (_) {} // no secure storage here (a test on the Mac): the in-memory token is enough
  }

  static Future<void> delete() async {
    _token = null; // gone for the network layer immediately
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }
}
