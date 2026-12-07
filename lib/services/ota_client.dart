import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import 'device_identity.dart';

/// Kết quả hỏi server OTA.
class OtaResult {
  /// Địa chỉ WebSocket để nói chuyện.
  final String? websocketUrl;
  final String websocketToken;

  /// Có giá trị khi máy chưa được thêm vào console xiaozhi.me.
  final String? activationCode;
  final String? activationMessage;

  OtaResult({
    this.websocketUrl,
    this.websocketToken = '',
    this.activationCode,
    this.activationMessage,
  });

  bool get needsActivation => activationCode != null;
}

/// Giao tiếp với server OTA của Xiaozhi: lấy địa chỉ WebSocket và mã kích hoạt.
class OtaClient {
  final DeviceIdentity identity;

  OtaClient(this.identity);

  Map<String, String> get _headers => {
        'Device-Id': identity.deviceId,
        'Client-Id': identity.clientId,
        'Content-Type': 'application/json',
        'User-Agent':
            '${AppConfig.boardType}/${AppConfig.appName}-${AppConfig.appVersion}',
        'Accept-Language': 'en-US',
        'Activation-Version': '1',
      };

  Future<OtaResult> fetch() async {
    final body = {
      'version': 2,
      'language': 'en-US',
      'mac_address': identity.deviceId,
      'uuid': identity.clientId,
      'application': {
        'name': AppConfig.appName,
        'version': AppConfig.appVersion,
      },
      'board': {
        'type': AppConfig.boardType,
        'name': AppConfig.appName,
        'mac': identity.deviceId,
      },
    };
    final res = await http
        .post(Uri.parse(identity.otaUrl),
            headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      throw Exception('Server OTA trả về lỗi ${res.statusCode}');
    }
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;

    String? wsUrl;
    var token = '';
    final ws = data['websocket'];
    if (ws is Map) {
      wsUrl = ws['url'] as String?;
      token = (ws['token'] as String?) ?? '';
    }

    String? code;
    String? message;
    final act = data['activation'];
    if (act is Map && act['code'] != null) {
      code = act['code'].toString();
      message = act['message']?.toString();
    }

    return OtaResult(
      websocketUrl: wsUrl,
      websocketToken: token,
      activationCode: code,
      activationMessage: message,
    );
  }

  /// Hỏi server xem mã kích hoạt đã được nhập trên console chưa.
  /// Trả về true khi đã kích hoạt (HTTP 200), false khi còn chờ (HTTP 202).
  Future<bool> checkActivated() async {
    final base = identity.otaUrl.endsWith('/')
        ? identity.otaUrl.substring(0, identity.otaUrl.length - 1)
        : identity.otaUrl;
    final res = await http
        .post(Uri.parse('$base/activate'), headers: _headers, body: '{}')
        .timeout(const Duration(seconds: 12));
    return res.statusCode == 200;
  }
}
