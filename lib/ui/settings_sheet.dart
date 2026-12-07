import 'package:flutter/material.dart';

import '../config.dart';
import '../services/capy_session.dart';
import '../services/device_identity.dart';
import 'capy_colors.dart';

/// Cài đặt dành cho nhân viên (giữ 3 giây vào tên trung tâm để mở).
Future<void> showSettingsSheet(BuildContext context, CapySession s) {
  final id = s.identity;
  final otaCtrl =
      TextEditingController(text: id?.otaUrl ?? AppConfig.defaultOtaUrl);

  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
          24, 20, 24, 24 + MediaQuery.of(ctx).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Cài đặt Capy',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: CapyColors.ink)),
          const SizedBox(height: 12),
          _row('Mã máy (Device-Id)', id?.deviceId ?? '-'),
          _row('Client-Id', id?.clientId ?? '-'),
          _row('Phiên bản', AppConfig.appVersion),
          const SizedBox(height: 12),
          TextField(
            controller: otaCtrl,
            decoration: const InputDecoration(
              labelText: 'Địa chỉ OTA của server',
              helperText:
                  'Mặc định là xiaozhi.me. Đổi khi tự host server trên NAS.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 12, children: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: CapyColors.green),
              onPressed: () async {
                await DeviceIdentity.saveOtaUrl(otaCtrl.text);
                if (ctx.mounted) Navigator.pop(ctx);
                await s.reconfigure();
              },
              child: const Text('Lưu và kết nối lại'),
            ),
            OutlinedButton(
              onPressed: () async {
                await DeviceIdentity.saveOtaUrl(AppConfig.defaultOtaUrl);
                if (ctx.mounted) Navigator.pop(ctx);
                await s.reconfigure();
              },
              child: const Text('Về server xiaozhi.me'),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: CapyColors.red),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: ctx,
                  builder: (d) => AlertDialog(
                    title: const Text('Đặt lại mã máy?'),
                    content: const Text(
                        'Capy sẽ hiện mã kích hoạt mới và phải thêm lại trên xiaozhi.me.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(d, false),
                          child: const Text('Huỷ')),
                      TextButton(
                          onPressed: () => Navigator.pop(d, true),
                          child: const Text('Đặt lại')),
                    ],
                  ),
                );
                if (ok != true) return;
                await DeviceIdentity.reset();
                if (ctx.mounted) Navigator.pop(ctx);
                await s.reconfigure();
              },
              child: const Text('Đặt lại mã máy'),
            ),
          ]),
        ],
      ),
    ),
  );
}

Widget _row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
            width: 150,
            child: Text(k,
                style: const TextStyle(color: CapyColors.inkSoft, fontSize: 15))),
        Expanded(
            child: SelectableText(v,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: CapyColors.ink))),
      ]),
    );
