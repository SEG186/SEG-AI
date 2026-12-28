import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../services/capy_session.dart';
import '../services/device_identity.dart';
import '../services/wake_word.dart';
import '../services/windows_kiosk.dart';
import 'capy_colors.dart';

/// Cài đặt dành cho nhân viên (giữ 3 giây vào tên trung tâm để mở).
Future<void> showSettingsSheet(BuildContext context, CapySession s) {
  final id = s.identity;
  final otaCtrl =
      TextEditingController(text: id?.otaUrl ?? AppConfig.defaultOtaUrl);

  WindowsKiosk.allowKeyboard(true);
  final sheet = showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
          24, 20, 24, 24 + MediaQuery.of(ctx).viewInsets.bottom),
      child: SingleChildScrollView(
       child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Cài đặt SEG AI',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: CapyColors.ink)),
          const SizedBox(height: 12),
          _row('Nhiệm vụ', s.mission.name),
          _row('Agent nên gắn', s.mission.agentName),
          _row('Mã máy (Device-Id)', id?.deviceId ?? '-'),
          _row('Client-Id', id?.clientId ?? '-'),
          _row('Phiên bản', AppConfig.appVersion),
          const SizedBox(height: 12),
          const Text('Prompt gợi ý cho agent (dán vào Role Introduction):',
              style: TextStyle(fontSize: 14, color: CapyColors.inkSoft)),
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(maxHeight: 140),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: CapyColors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SingleChildScrollView(
              child: SelectableText(s.missionPrompt,
                  style: const TextStyle(fontSize: 13, color: CapyColors.ink)),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: s.missionPrompt));
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Đã copy prompt')),
                  );
                }
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy prompt'),
            ),
          ),
          const SizedBox(height: 8),
          const Text('Gọi bằng giọng nói',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: CapyColors.ink)),
          StatefulBuilder(
            builder: (ctx3, setLocal) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bé gọi tên là nhân vật trả lời'),
                  subtitle: Text(s.wakeEnabled && !s.wakeActive
                      ? 'Đang tải mô hình nghe…'
                      : 'Nghe ngay trên máy, không gửi âm thanh lên mạng cho tới khi bé gọi.'),
                  value: s.wakeEnabled,
                  onChanged: (v) async {
                    await s.setWake(enabled: v);
                    setLocal(() {});
                  },
                ),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final p in kWakePhrases)
                    ChoiceChip(
                      label: Text(p.label),
                      selected: s.wakePhraseId == p.id,
                      onSelected: s.wakeEnabled
                          ? (_) async {
                              await s.setWake(phraseId: p.id);
                              setLocal(() {});
                            }
                          : null,
                    ),
                ]),
                const SizedBox(height: 4),
                const Text(
                  'Nhận cả “Hi / Hey / Hello + tên”. Gọi rõ, cách máy dưới 1,5 m.',
                  style: TextStyle(fontSize: 13, color: CapyColors.inkSoft),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text('Nhép miệng',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: CapyColors.ink)),
          StatefulBuilder(
            builder: (ctx2, setLocal) => Column(children: [
              Row(children: [
                const SizedBox(
                    width: 150,
                    child: Text('Độ trễ loa',
                        style: TextStyle(color: CapyColors.inkSoft))),
                Expanded(
                  child: Slider(
                    value: s.lipLatencyMs.toDouble().clamp(0, 500),
                    min: 0,
                    max: 500,
                    divisions: 25,
                    label: '${s.lipLatencyMs} ms',
                    onChanged: (v) {
                      s.setLipSync(latencyMs: v.round());
                      setLocal(() {});
                    },
                  ),
                ),
                SizedBox(width: 64, child: Text('${s.lipLatencyMs} ms')),
              ]),
              Row(children: [
                const SizedBox(
                    width: 150,
                    child: Text('Độ nhạy miệng',
                        style: TextStyle(color: CapyColors.inkSoft))),
                Expanded(
                  child: Slider(
                    value: s.lipSensitivity.clamp(0.5, 3.0),
                    min: 0.5,
                    max: 3.0,
                    divisions: 25,
                    label: s.lipSensitivity.toStringAsFixed(1),
                    onChanged: (v) {
                      s.setLipSync(sensitivity: v);
                      setLocal(() {});
                    },
                  ),
                ),
                SizedBox(
                    width: 64, child: Text('×${s.lipSensitivity.toStringAsFixed(1)}')),
              ]),
              const Text(
                'Miệng mở trước tiếng → tăng độ trễ. Miệng ít mở → tăng độ nhạy.',
                style: TextStyle(fontSize: 13, color: CapyColors.inkSoft),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          _MusicSection(session: s),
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
          if (WindowsKiosk.supported) const _WindowsKioskSection(),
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
                    content: Text(
                        'Nhiệm vụ "${s.mission.name}" sẽ hiện mã kích hoạt mới và phải thêm lại trên xiaozhi.me.'),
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
                await DeviceIdentity.reset(s.mission.id);
                if (ctx.mounted) Navigator.pop(ctx);
                await s.reconfigure();
              },
              child: const Text('Đặt lại mã nhiệm vụ này'),
            ),
          ]),
        ],
      ),
      ),
    ),
  );
  return sheet.whenComplete(() => WindowsKiosk.allowKeyboard(false));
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

/// Thư mục nhạc trên NAS để AI mở nhạc theo yêu cầu.
class _MusicSection extends StatefulWidget {
  final CapySession session;
  const _MusicSection({required this.session});

  @override
  State<_MusicSection> createState() => _MusicSectionState();
}

class _MusicSectionState extends State<_MusicSection> {
  late final TextEditingController _src;
  late final TextEditingController _user;
  late final TextEditingController _pass;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final m = widget.session.music;
    _src = TextEditingController(text: m.source);
    _user = TextEditingController(text: m.user);
    _pass = TextEditingController(text: m.pass);
  }

  @override
  void dispose() {
    _src.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _saveAndScan() async {
    setState(() => _busy = true);
    final m = widget.session.music;
    await m.save(_src.text, _user.text, _pass.text);
    await m.scan();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.session.music;
    final isWin = WindowsKiosk.supported;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CapyColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Nhạc từ NAS (bé nói "Play Baby Shark")',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 4),
        Text(
          isWin
              ? 'Máy tính: dán thư mục mạng, vd. \\\\192.168.1.50\\music. '
                  'Hoặc WebDAV: http://192.168.1.50:5005/music'
              : 'Điện thoại / iPad: dùng WebDAV của NAS, '
                  'vd. http://192.168.1.50:5005/music',
          style: const TextStyle(fontSize: 13, color: CapyColors.inkSoft),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _src,
          decoration: const InputDecoration(
            labelText: 'Thư mục nhạc',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _user,
              decoration: const InputDecoration(
                labelText: 'Tài khoản NAS (WebDAV)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _pass,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Mật khẩu',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: CapyColors.green),
              onPressed: _busy ? null : _saveAndScan,
              child: Text(_busy ? 'Đang quét…' : 'Lưu và quét nhạc'),
            ),
            if (m.playing)
              OutlinedButton(
                onPressed: () async {
                  await widget.session.stopMusic();
                  if (mounted) setState(() {});
                },
                child: const Text('Tắt nhạc'),
              ),
            Text(m.status,
                style: const TextStyle(fontSize: 13, color: CapyColors.inkSoft)),
          ],
        ),
        const Text(
          'Sau khi lưu, bấm nói chuyện lại để AI nhận lệnh mở nhạc.',
          style: TextStyle(fontSize: 12, color: CapyColors.inkSoft),
        ),
      ]),
    );
  }
}

/// Cài đặt cho máy tính Windows 2 màn hình.
class _WindowsKioskSection extends StatefulWidget {
  const _WindowsKioskSection();

  @override
  State<_WindowsKioskSection> createState() => _WindowsKioskSectionState();
}

class _WindowsKioskSectionState extends State<_WindowsKioskSection> {
  late final List<KioskDisplay> _displays = WindowsKiosk.displays();

  Future<void> _update(VoidCallback change) async {
    setState(change);
    await WindowsKiosk.save();
    await WindowsKiosk.apply();
    WindowsKiosk.allowKeyboard(true); // vẫn đang mở Cài đặt
  }

  @override
  Widget build(BuildContext context) {
    final target = WindowsKiosk.target();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Máy tính (Windows)',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: CapyColors.ink)),
          const SizedBox(height: 6),
          const Text('Hiện app trên màn hình:',
              style: TextStyle(fontSize: 14, color: CapyColors.inkSoft)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in _displays)
              ChoiceChip(
                label: Text(d.label),
                selected: target?.index == d.index,
                onSelected: (_) => _update(() => WindowsKiosk.displayIndex = d.index),
              ),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Toàn màn hình (chế độ quầy lễ tân)'),
            subtitle: const Text('Không viền, không có nút đóng để học sinh bấm nhầm.'),
            value: WindowsKiosk.enabled,
            onChanged: (v) => _update(() => WindowsKiosk.enabled = v),
          ),
          if (_displays.length > 1)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Không giành bàn phím của nhân viên'),
              subtitle: const Text(
                  'Học sinh chạm vào app không làm mất chỗ đang gõ ở màn hình làm việc.'),
              value: WindowsKiosk.noActivate,
              onChanged: (v) => _update(() => WindowsKiosk.noActivate = v),
            ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: CapyColors.red),
            onPressed: WindowsKiosk.quit,
            icon: const Icon(Icons.power_settings_new_rounded),
            label: const Text('Thoát app'),
          ),
        ],
      ),
    );
  }
}
