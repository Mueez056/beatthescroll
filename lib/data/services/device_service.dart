import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Gives every installation a stable random id. Used to lock a running focus
/// session to a single device (multiple-device cheating prevention).
class DeviceService {
  DeviceService(this._prefs);
  final SharedPreferences _prefs;

  static const _key = 'device_id';

  String get deviceId {
    final existing = _prefs.getString(_key);
    if (existing != null) return existing;
    final id = const Uuid().v4();
    _prefs.setString(_key, id);
    return id;
  }
}
