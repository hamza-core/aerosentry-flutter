import 'package:shared_preferences/shared_preferences.dart';

// DATA - the notification choices, the storage figures and the appearance, kept on this phone. The server has no
// settings functions yet (Feature 10). The storage numbers (used / total) are DEMO values, not a real disk reading.
class LocalSettings {
  static Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  // ---- notifications (per user)
  static Future<Map<String, bool>> notifications(String userId) async {
    final p = await _p;
    return {
      'intruderDetected': p.getBool('notif.$userId.intruderDetected') ?? true,
      'missionFailures': p.getBool('notif.$userId.missionFailures') ?? true,
      'cameraOffline': p.getBool('notif.$userId.cameraOffline') ?? false,
    };
  }

  static Future<void> setNotification(String userId, String key, bool value) async => (await _p).setBool('notif.$userId.$key', value);

  // ---- storage and retention (per property)
  static const totalGB = 256;
  static const usedGB = 84; // demo value
  static const retentionChoices = [7, 14, 30, 60, 90];

  static Future<int> retentionDays(String propertyId) async => (await _p).getInt('retention.$propertyId') ?? 30;
  static Future<void> setRetentionDays(String propertyId, int days) async => (await _p).setInt('retention.$propertyId', days);

  // ---- appearance: 'system', 'light' or 'dark'
  static Future<String> appearance() async => (await _p).getString('appearance') ?? 'system';
  static Future<void> setAppearance(String value) async => (await _p).setString('appearance', value);
}
