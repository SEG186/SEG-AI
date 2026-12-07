import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../config.dart';

/// Mã định danh của máy (tablet/điện thoại) với server Xiaozhi.
///
/// Server coi mỗi máy là một "thiết bị" như con robot ESP32, nhận diện bằng
/// một địa chỉ dạng MAC (Device-Id) và một UUID (Client-Id). Cả hai được tạo
/// ngẫu nhiên một lần rồi lưu lại, nên cài lại app sẽ phải kích hoạt lại.
class DeviceIdentity {
  static const _kDeviceId = 'device_id_mac';
  static const _kClientId = 'client_id';
  static const _kOtaUrl = 'ota_url';

  final String deviceId;
  final String clientId;
  final String otaUrl;

  DeviceIdentity._(this.deviceId, this.clientId, this.otaUrl);

  static Future<DeviceIdentity> load() async {
    final prefs = await SharedPreferences.getInstance();
    var deviceId = prefs.getString(_kDeviceId);
    if (deviceId == null || deviceId.isEmpty) {
      deviceId = _randomMac();
      await prefs.setString(_kDeviceId, deviceId);
    }
    var clientId = prefs.getString(_kClientId);
    if (clientId == null || clientId.isEmpty) {
      clientId = const Uuid().v4();
      await prefs.setString(_kClientId, clientId);
    }
    final otaUrl = prefs.getString(_kOtaUrl) ?? AppConfig.defaultOtaUrl;
    return DeviceIdentity._(deviceId, clientId, otaUrl);
  }

  static Future<void> saveOtaUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kOtaUrl, url.trim());
  }

  /// Xoá mã máy: lần mở sau app tạo mã mới và hiện mã kích hoạt mới.
  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kDeviceId);
    await prefs.remove(_kClientId);
  }

  static String _randomMac() {
    final r = Random.secure();
    final bytes = List<int>.generate(6, (_) => r.nextInt(256));
    // Bit "locally administered", không trùng MAC thật của hãng nào.
    bytes[0] = (bytes[0] & 0xFC) | 0x02;
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(':');
  }
}
