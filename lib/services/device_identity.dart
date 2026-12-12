import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../config.dart';

/// Mã định danh của máy với server Xiaozhi, RIÊNG cho từng nhiệm vụ.
///
/// Server coi mỗi mã như một "thiết bị" gắn với một agent. Mỗi nhiệm vụ
/// có mã riêng, nhờ vậy mỗi nhiệm vụ gắn được với một agent (prompt) khác.
/// Nhiệm vụ đầu tiên ('chat') dùng lại mã cũ để không phải kích hoạt lại.
class DeviceIdentity {
  static const _kOtaUrl = 'ota_url';
  static const _defaultMission = 'chat';

  final String missionId;
  final String deviceId;
  final String clientId;
  final String otaUrl;

  DeviceIdentity._(this.missionId, this.deviceId, this.clientId, this.otaUrl);

  static String _deviceKey(String m) =>
      m == _defaultMission ? 'device_id_mac' : 'device_id_mac_$m';
  static String _clientKey(String m) =>
      m == _defaultMission ? 'client_id' : 'client_id_$m';

  static Future<DeviceIdentity> load(String missionId) async {
    final prefs = await SharedPreferences.getInstance();
    var deviceId = prefs.getString(_deviceKey(missionId));
    if (deviceId == null || deviceId.isEmpty) {
      deviceId = _randomMac();
      await prefs.setString(_deviceKey(missionId), deviceId);
    }
    var clientId = prefs.getString(_clientKey(missionId));
    if (clientId == null || clientId.isEmpty) {
      clientId = const Uuid().v4();
      await prefs.setString(_clientKey(missionId), clientId);
    }
    final otaUrl = prefs.getString(_kOtaUrl) ?? AppConfig.defaultOtaUrl;
    return DeviceIdentity._(missionId, deviceId, clientId, otaUrl);
  }

  static Future<void> saveOtaUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kOtaUrl, url.trim());
  }

  /// Xoá mã máy của một nhiệm vụ: lần sau hiện mã kích hoạt mới.
  static Future<void> reset(String missionId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_deviceKey(missionId));
    await prefs.remove(_clientKey(missionId));
  }

  static String _randomMac() {
    final r = Random.secure();
    final bytes = List<int>.generate(6, (_) => r.nextInt(256));
    bytes[0] = (bytes[0] & 0xFC) | 0x02; // "locally administered"
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(':');
  }
}

/// Lưu lựa chọn nhân vật và nhiệm vụ.
class AppPrefs {
  static const _kCharacter = 'character_id';
  static const _kMission = 'mission_id';

  static Future<(String?, String?)> load() async {
    final p = await SharedPreferences.getInstance();
    return (p.getString(_kCharacter), p.getString(_kMission));
  }

  static Future<void> saveCharacter(String id) async =>
      (await SharedPreferences.getInstance()).setString(_kCharacter, id);

  static Future<(bool?, String?)> loadWake() async {
    final p = await SharedPreferences.getInstance();
    return (p.getBool('wake_enabled'), p.getString('wake_phrase'));
  }

  static Future<void> saveWake(bool enabled, String phrase) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('wake_enabled', enabled);
    await p.setString('wake_phrase', phrase);
  }

  static Future<(int?, double?)> loadLipSync() async {
    final p = await SharedPreferences.getInstance();
    return (p.getInt('lip_latency_ms'), p.getDouble('lip_sensitivity'));
  }

  static Future<void> saveLipSync(int latencyMs, double sensitivity) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('lip_latency_ms', latencyMs);
    await p.setDouble('lip_sensitivity', sensitivity);
  }

  static Future<void> saveMission(String id) async =>
      (await SharedPreferences.getInstance()).setString(_kMission, id);
}
