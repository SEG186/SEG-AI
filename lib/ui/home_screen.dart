import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config.dart';

import '../models/character.dart';
import '../models/mission.dart';
import '../services/capy_session.dart';
import 'exam_overlays.dart';
import 'capy_colors.dart';
import 'capy_mascot.dart';
import 'settings_sheet.dart';

class HomeScreen extends StatefulWidget {
  final CapySession session;
  const HomeScreen({super.key, required this.session});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  CapySession get s => widget.session;
  String get n => s.character.name;

  Widget _mascot({required CapyState state, required double size}) {
    // Nhân vật tự xử lý chạm, vuốt, vuốt ve (như Talking Tom).
    return CapyMascot(session: s, size: size);
  }


  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final c in kCharacters) {
      for (final f in CapyFace.values) {
        precacheImage(AssetImage(c.assetFor(f)), context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CapyColors.background,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: s,
          builder: (context, _) => LayoutBuilder(builder: (context, box) {
            final landscape = box.maxWidth > box.maxHeight * 1.1;
            return Stack(children: [
              Positioned.fill(
                  child: landscape ? _landscape(box) : _portrait(box)),
              // Thẻ đề IELTS Part 2 và bảng điểm cuối buổi (AI bật qua MCP).
              if (s.countdown != null && s.cueCard == null)
                CountdownChip(session: s),
              if (s.cueCard != null) CueCardOverlay(session: s),
              if (s.report != null) ReportOverlay(session: s),
            ]);
          }),
        ),
      ),
    );
  }

  // ---------------- Bố cục ----------------

  Widget _portrait(BoxConstraints box) {
    final pad = box.maxWidth * 0.06;
    final mascot = math.min(box.maxWidth * 0.82, box.maxHeight * 0.42);
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 12, pad, 20),
      child: Column(
        children: [
          _header(),
          const SizedBox(height: 12),
          _topBlock(),
          Expanded(
            child: Center(
              child: _mascot(state: s.state, size: mascot),
            ),
          ),
          _bottomBlock(),
        ],
      ),
    );
  }

  Widget _landscape(BoxConstraints box) {
    // Điện thoại nằm ngang: màn thấp, dùng bố cục 3 cột cho khung chat cao hết cỡ.
    if (box.maxHeight < 560) return _landscapeCompact(box);
    // iPad (4:3) và PC: cột nhân vật rộng hơn (11/20). Ảnh có viền trong suốt
    // nên khung vuông được tràn ra ngoài cột một chút để nhân vật to hơn.
    final mascot = math.min(box.maxHeight * 0.88, box.maxWidth * 0.56);
    // Màn hình ngang (PC, tablet nằm ngang): logo to ở góc trên trái,
    // nằm đè lên nền chứ không chiếm chỗ, để nhân vật vẫn to.
    final logoH = (box.maxHeight * 0.22).clamp(76.0, 360.0);
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 20),
          child: Row(
            children: [
              Expanded(
                flex: 11,
                child: OverflowBox(
                  minWidth: 0,
                  minHeight: 0,
                  maxWidth: mascot,
                  maxHeight: mascot,
                  alignment: Alignment.bottomCenter,
                  child: _mascot(state: s.state, size: mascot),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                flex: 9,
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Column(
                    children: [
                      Expanded(child: _ChatPanel(session: s, fallback: _topBlock())),
                      const SizedBox(height: 20),
                      _bottomBlock(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: 12,
          left: 28,
          right: 28,
          child: _header(logoHeight: logoH),
        ),
      ],
    );
  }

  /// Điện thoại nằm ngang: [nhân vật] [khung chat cao hết màn] [nút + chọn].
  Widget _landscapeCompact(BoxConstraints box) {
    final logoH = (box.maxHeight * 0.2).clamp(48.0, 90.0);
    // Cột nhân vật chiếm 5/14 bề ngang. Ảnh nhân vật có viền trong suốt hai bên
    // nên cho khung vuông rộng hơn cột một chút (tràn vào khoảng trống) để
    // nhân vật to, gần cao hết màn hình.
    final colW = (box.maxWidth - 32 - 24) * 5 / 14;
    final mascot = math.min(box.maxHeight * 0.98, colW * 1.3);
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 5,
                child: OverflowBox(
                  minWidth: 0,
                  minHeight: 0,
                  maxWidth: mascot,
                  maxHeight: mascot,
                  alignment: Alignment.bottomCenter,
                  child: _mascot(state: s.state, size: mascot),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 6,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: _ChatPanel(
                      session: s, fallback: _topBlock(), compact: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: Column(
                  children: [
                    // Chừa chỗ cho chữ "Trực tuyến" ở góc phải trên.
                    SizedBox(height: logoH * 0.55),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          child: _bottomBlock(vertical: true),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: 8,
          left: 16,
          right: 16,
          child: _header(logoHeight: logoH),
        ),
      ],
    );
  }

  // ---------------- Thanh trên cùng ----------------

  Widget _header({double? logoHeight}) {
    final online = s.state != CapyState.offline &&
        s.state != CapyState.starting &&
        s.state != CapyState.noMic;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Giữ 3 giây vào logo trung tâm để mở Cài đặt (dành cho nhân viên).
        _HoldToOpen(
          onOpen: () => showSettingsSheet(context, s),
          child: Semantics(
            label: 'Anh Ngữ Hướng Dương',
            child: Image.asset(
              'assets/brand/logo.png',
              height: logoHeight ??
                  (MediaQuery.of(context).size.shortestSide >= 600 ? 76 : 54),
              fit: BoxFit.contain,
            ),
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            // Kèm số phiên bản để dễ biết máy đang chạy bản nào.
            '${online ? 'Trực tuyến' : 'Ngoại tuyến'} · v${AppConfig.appVersion}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: online ? CapyColors.green : CapyColors.red,
            ),
          ),
        ),
      ],
    );
  }

  // ---------------- Phần chữ phía trên ----------------

  Widget _topBlock() {
    switch (s.state) {
      case CapyState.starting:
        return _card(title: '$n đang thức dậy…', sub: 'Chờ một chút nhé');
      case CapyState.activation:
        return _activationCard();
      case CapyState.noMic:
        return _card(
          title: '$n cần micro',
          sub: 'Hãy cho phép app dùng micro trong Cài đặt của máy, rồi bấm nút bên dưới.',
        );
      case CapyState.offline:
        return Column(children: [
          _pill('Mất kết nối', CapyColors.red),
          const SizedBox(height: 10),
          _card(
            title: '$n đang tìm mạng…',
            sub: 'Kiểm tra Wi-Fi của máy. $n sẽ tự thử lại.',
          ),
        ]);
      case CapyState.idle:
        if (s.playingMusic) {
          return Column(children: [
            _pill('♪ $n đang mở nhạc ♪', CapyColors.orange),
            const SizedBox(height: 10),
            _card(
              title: s.musicTitle ?? '',
              sub: 'Chạm vào $n để tắt nhạc'
                  '${s.wakeActive ? ', hoặc gọi “${s.wakeLabel}” để nói chuyện' : ''}.',
            ),
          ]);
        }
        if (s.sleeping) {
          return _card(
            title: '$n đang ngủ… Zzz',
            sub: s.wakeActive
                ? 'Gọi “${s.wakeLabel}” hoặc bấm nút xanh để đánh thức $n nhé!'
                : 'Bấm nút xanh để đánh thức $n và nói chuyện nhé!',
          );
        }
        return _card(
          title: 'Hi! Mình là $n',
          sub: s.mission.idleHint.replaceAll('{name}', n) +
              (s.wakeActive ? '\nHoặc gọi “${s.wakeLabel}” nha!' : ''),
        );
      case CapyState.connecting:
        return Column(children: [
          _pill('$n đang chuẩn bị…', CapyColors.green),
        ]);
      case CapyState.listening:
        return Column(children: [
          _pill('$n đang nghe bạn nói…', CapyColors.green),
          const SizedBox(height: 10),
          _childBubble(s.childText.isEmpty ? 'Bạn nói đi, $n nghe nè!' : s.childText,
              placeholder: s.childText.isEmpty),
        ]);
      case CapyState.thinking:
        return Column(children: [
          _pill('$n đang nghĩ…', CapyColors.purple),
          const SizedBox(height: 10),
          _childBubble(s.childText),
        ]);
      case CapyState.speaking:
        if (s.parrot) {
          return Column(children: [_pill('$n nhại lại nè!', CapyColors.orange)]);
        }
        return Column(children: [
          _pill('$n đang nói', CapyColors.orange),
          const SizedBox(height: 10),
          _capyBubble(s.capyText.isEmpty ? '…' : s.capyText),
        ]);
      case CapyState.oops:
        return Column(children: [
          _pill('$n chưa nghe rõ', CapyColors.red),
          const SizedBox(height: 10),
          _card(
            title: 'Oops! Say it again?',
            sub: '$n chưa nghe rõ. Bạn nói to hơn một chút nhé!',
          ),
        ]);
    }
  }

  Widget _activationCard() {
    final code = s.activationCode ?? '------';
    return _card(
      titleWidget: Column(children: [
        Text(
          'Kích hoạt: ${s.mission.name}',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 24, fontWeight: FontWeight.w800, color: CapyColors.ink),
        ),
        const SizedBox(height: 6),
        FittedBox(
          child: Text(
            code.split('').join(' '),
            style: const TextStyle(
              fontSize: 52,
              fontWeight: FontWeight.w800,
              color: CapyColors.green,
              letterSpacing: 2,
            ),
          ),
        ),
        if (s.activationCode != null) ...[
          const SizedBox(height: 8),
          // Quét bằng app SEG Admin (hoặc camera điện thoại) để thêm máy nhanh
          // trên xiaozhi.me/console/agents.
          Container(
            padding: const EdgeInsets.all(6),
            color: Colors.white,
            child: QrImageView(
              data: activationLink(code, s.mission.agentName),
              version: QrVersions.auto,
              size: 140,
            ),
          ),
          const Text('Chụp ảnh màn hình, gởi trung tâm kích hoạt',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: CapyColors.inkSoft)),
        ],
      ]),
      sub: 'Gởi tin nhắn nội dung: "Kích Hoạt SEG AI $code" để kích hoạt AI',
    );
  }

  // ---------------- Phần nút phía dưới ----------------

  Widget _bottomBlock({bool vertical = false}) {
    final st = s.state;
    final children = <Widget>[];

    if (st == CapyState.listening) {
      children.add(const _VoiceBars());
      children.add(const SizedBox(height: 14));
    } else if (st == CapyState.thinking) {
      children.add(_ThinkingDots(name: n));
      children.add(const SizedBox(height: 14));
    } else if (st == CapyState.speaking && s.stars > 0) {
      children.add(_starChip());
      children.add(const SizedBox(height: 14));
    }

    final btn = _buttonFor(st);
    if (btn != null) {
      children.add(_BigButton(
        label: btn.label,
        icon: btn.icon,
        color: btn.color,
        shadow: btn.shadow,
        onTap: s.onMainButton,
      ));
    }

    if (st == CapyState.idle || st == CapyState.activation) {
      children.add(const SizedBox(height: 16));
      children.add(_selectors(vertical: vertical));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: children);
  }

  _BtnSpec? _buttonFor(CapyState st) {
    // Nhại giọng: không cần nút, bé cứ nói là nhân vật nhại lại.
    if (s.parrot && st != CapyState.noMic) return null;
    switch (st) {
      case CapyState.idle:
        return const _BtnSpec('Bấm để nói', Icons.mic_rounded,
            CapyColors.green, CapyColors.greenDark);
      case CapyState.listening:
      case CapyState.connecting:
        return const _BtnSpec('Dừng', Icons.stop_rounded, CapyColors.orange,
            CapyColors.orangeDark);
      case CapyState.thinking:
        return null;
      case CapyState.speaking:
        return const _BtnSpec('Nói tiếp', Icons.mic_rounded, CapyColors.green,
            CapyColors.greenDark);
      case CapyState.oops:
        return const _BtnSpec('Nói lại', Icons.mic_rounded, CapyColors.green,
            CapyColors.greenDark);
      case CapyState.offline:
        return const _BtnSpec('Thử lại', Icons.refresh_rounded,
            CapyColors.green, CapyColors.greenDark);
      case CapyState.noMic:
        return const _BtnSpec('Cho phép micro', Icons.mic_rounded,
            CapyColors.green, CapyColors.greenDark);
      case CapyState.starting:
      case CapyState.activation:
        return null;
    }
  }

  Widget _selectors({bool vertical = false}) {
    if (vertical) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        _SelectorChip(
          icon: Icons.face_retouching_natural_rounded,
          label: 'Nhân vật',
          value: s.character.name,
          onTap: () => _pickCharacter(),
        ),
        const SizedBox(height: 8),
        _SelectorChip(
          icon: s.mission.icon,
          label: 'Nhiệm vụ',
          value: s.mission.name,
          onTap: () => _pickMission(),
        ),
      ]);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: _SelectorChip(
            icon: Icons.face_retouching_natural_rounded,
            label: 'Nhân vật',
            value: s.character.name,
            onTap: () => _pickCharacter(),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: _SelectorChip(
            icon: s.mission.icon,
            label: 'Nhiệm vụ',
            value: s.mission.name,
            onTap: () => _pickMission(),
          ),
        ),
      ],
    );
  }

  Future<void> _pickCharacter() async {
    s.wake();
    final c = await showModalBottomSheet<Character>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Chọn nhân vật',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: CapyColors.ink)),
          const SizedBox(height: 14),
          Wrap(spacing: 14, runSpacing: 14, children: [
            for (final c in kCharacters)
              _CharacterCard(
                character: c,
                selected: c.id == s.character.id,
                onTap: () => Navigator.pop(ctx, c),
              ),
          ]),
        ]),
      ),
    );
    if (c != null) await s.setCharacter(c);
  }

  Future<void> _pickMission() async {
    s.wake();
    final m = await showModalBottomSheet<Mission>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Chọn nhiệm vụ',
                style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: CapyColors.ink)),
            const SizedBox(height: 8),
            // Màn thấp (điện thoại nằm ngang): danh sách cuộn được.
            Flexible(
              child: ListView(shrinkWrap: true, children: [
            for (final m in kMissions)
              ListTile(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                selected: m.id == s.mission.id,
                selectedTileColor: CapyColors.greenPale,
                leading: CircleAvatar(
                  backgroundColor: m.id == s.mission.id
                      ? CapyColors.green
                      : CapyColors.background,
                  child: Icon(m.icon,
                      color: m.id == s.mission.id
                          ? Colors.white
                          : CapyColors.inkSoft),
                ),
                title: Text(m.name,
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: CapyColors.ink)),
                subtitle: Text(m.description,
                    style: const TextStyle(
                        fontSize: 14, color: CapyColors.inkSoft)),
                trailing: m.id == s.mission.id
                    ? const Icon(Icons.check_circle_rounded,
                        color: CapyColors.green)
                    : null,
                onTap: () => Navigator.pop(ctx, m),
              ),
              ]),
            ),
          ]),
        ),
      ),
    );
    if (m != null) await s.setMission(m);
  }

  Widget _starChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: CapyColors.chipBorder, width: 2),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.star_rounded, color: CapyColors.star, size: 28),
        const SizedBox(width: 6),
        Text('Bạn có ${s.stars} ngôi sao',
            style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: CapyColors.inkSoft)),
      ]),
    );
  }

  // ---------------- Thành phần nhỏ ----------------

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(text,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800)),
      );

  Widget _card({String? title, Widget? titleWidget, String? sub}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: CapyColors.card,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(color: CapyColors.cardShadow, offset: Offset(0, 6)),
        ],
      ),
      child: Column(children: [
        if (titleWidget != null) titleWidget,
        if (title != null)
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 28,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: CapyColors.ink)),
        if (sub != null) ...[
          const SizedBox(height: 6),
          Text(sub,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 17, height: 1.3, color: CapyColors.inkSoft)),
        ],
      ]),
    );
  }

  Widget _childBubble(String text, {bool placeholder = false}) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: const BoxDecoration(
          color: CapyColors.greenPale,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
            bottomLeft: Radius.circular(24),
            bottomRight: Radius.circular(6),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Bạn',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF2E6B45))),
          Text(text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: placeholder ? 19 : 24,
                  height: 1.2,
                  fontWeight: placeholder ? FontWeight.w500 : FontWeight.w800,
                  color: const Color(0xFF1F3B2A))),
        ]),
      ),
    );
  }

  Widget _capyBubble(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
          bottomRight: Radius.circular(24),
          bottomLeft: Radius.circular(6),
        ),
        boxShadow: [
          BoxShadow(color: CapyColors.cardShadow, offset: Offset(0, 6)),
        ],
      ),
      child: Text(text,
          maxLines: 5,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              fontSize: 23,
              height: 1.25,
              fontWeight: FontWeight.w800,
              color: CapyColors.ink)),
    );
  }
}

class _BtnSpec {
  final String label;
  final IconData icon;
  final Color color;
  final Color shadow;
  const _BtnSpec(this.label, this.icon, this.color, this.shadow);
}

/// Nút tròn to, dễ bấm cho các bé.
class _BigButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color color;
  final Color shadow;
  final VoidCallback onTap;

  const _BigButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.shadow,
    required this.onTap,
  });

  @override
  State<_BigButton> createState() => _BigButtonState();
}

class _BigButtonState extends State<_BigButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) {
          setState(() => _down = false);
          widget.onTap();
        },
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 90),
            width: 110,
            height: 110,
            transform: Matrix4.translationValues(0, _down ? 6 : 0, 0),
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 6),
              boxShadow: [
                BoxShadow(
                  color: widget.shadow,
                  offset: Offset(0, _down ? 2 : 8),
                ),
              ],
            ),
            child: Icon(widget.icon, color: Colors.white, size: 50),
          ),
          const SizedBox(height: 8),
          Text(widget.label,
              style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: widget.shadow)),
        ]),
      ),
    );
  }
}

/// Các thanh sóng âm nhảy khi đang nghe.
class _VoiceBars extends StatefulWidget {
  const _VoiceBars();
  @override
  State<_VoiceBars> createState() => _VoiceBarsState();
}

class _VoiceBarsState extends State<_VoiceBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(7, (i) {
            final v = (math.sin(_c.value * 2 * math.pi + i * 0.9) + 1) / 2;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: 8,
              height: 10 + v * 28,
              decoration: BoxDecoration(
                color: i.isEven ? CapyColors.green : const Color(0xFF4DB070),
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// Ba chấm tím khi Capy đang nghĩ.
class _ThinkingDots extends StatefulWidget {
  final String name;
  const _ThinkingDots({required this.name});
  @override
  State<_ThinkingDots> createState() => _ThinkingDotsState();
}

class _ThinkingDotsState extends State<_ThinkingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final phase = (_c.value * 3 - i) % 3;
            final on = phase >= 0 && phase < 1;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 5),
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? CapyColors.purple : const Color(0xFFDCCDEE),
              ),
            );
          }),
        ),
      ),
      const SizedBox(height: 8),
      Text('Chờ ${widget.name} một chút nhé',
          style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: CapyColors.inkSoft)),
    ]);
  }
}

/// Phải giữ ngón tay đủ 3 giây mới mở, để các bé không vô tình mở Cài đặt.
class _HoldToOpen extends StatefulWidget {
  final Widget child;
  final VoidCallback onOpen;
  const _HoldToOpen({required this.child, required this.onOpen});

  @override
  State<_HoldToOpen> createState() => _HoldToOpenState();
}

class _HoldToOpenState extends State<_HoldToOpen> {
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) {
        _t?.cancel();
        _t = Timer(const Duration(seconds: 3), widget.onOpen);
      },
      onPointerUp: (_) => _t?.cancel(),
      onPointerCancel: (_) => _t?.cancel(),
      child: widget.child,
    );
  }
}

/// Nút chọn nhỏ dưới nút chính: "Nhân vật: Capy", "Nhiệm vụ: ...".
class _SelectorChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  const _SelectorChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: CapyColors.chipBorder, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: CapyColors.green, size: 24),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label,
                      style: const TextStyle(
                          fontSize: 12,
                          height: 1.1,
                          color: CapyColors.inkSoft)),
                  Text(value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          color: CapyColors.ink)),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.expand_more_rounded,
                color: CapyColors.inkSoft, size: 20),
          ]),
        ),
      ),
    );
  }
}

/// Thẻ nhân vật trong màn hình chọn nhân vật.
class _CharacterCard extends StatelessWidget {
  final Character character;
  final bool selected;
  final VoidCallback onTap;

  const _CharacterCard({
    required this.character,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? CapyColors.greenPale : CapyColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
            color: selected ? CapyColors.green : Colors.transparent,
            width: 3),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: SizedBox(
          width: 130,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(children: [
              Image.asset(character.thumbnail, height: 110),
              const SizedBox(height: 6),
              Text(character.name,
                  style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: CapyColors.ink)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Khung chat lớn bên phải (màn hình ngang/PC): hiện cả cuộc trò chuyện,
/// tin mới trượt lên từ dưới, tin cũ mờ dần ở mép trên.
class _ChatPanel extends StatefulWidget {
  final CapySession session;

  /// Nội dung hiện khi chưa có lời nào (lời chào, kích hoạt, mất mạng…).
  final Widget fallback;

  /// Màn thấp (điện thoại nằm ngang): chữ và khoảng cách nhỏ lại.
  final bool compact;

  const _ChatPanel(
      {required this.session, required this.fallback, this.compact = false});

  @override
  State<_ChatPanel> createState() => _ChatPanelState();
}

class _ChatPanelState extends State<_ChatPanel> {
  final _scroll = ScrollController();
  int _lastCount = 0;
  String _lastText = '';

  CapySession get s => widget.session;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _autoScroll() {
    final h = s.history;
    final text = h.isEmpty ? '' : h.last.text;
    if (h.length == _lastCount && text == _lastText) return;
    _lastCount = h.length;
    _lastText = text;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    });
  }

  String? _pill() {
    switch (s.state) {
      case CapyState.listening:
        return '${s.character.name} đang nghe bạn nói…';
      case CapyState.thinking:
        return '${s.character.name} đang nghĩ…';
      case CapyState.speaking:
        return s.parrot
            ? '${s.character.name} nhại lại nè!'
            : '${s.character.name} đang nói';
      case CapyState.connecting:
        return '${s.character.name} đang chuẩn bị…';
      case CapyState.oops:
        return '${s.character.name} chưa nghe rõ';
      default:
        return null;
    }
  }

  Color _pillColor() {
    switch (s.state) {
      case CapyState.thinking:
        return CapyColors.purple;
      case CapyState.speaking:
        return CapyColors.orange;
      case CapyState.oops:
        return CapyColors.red;
      default:
        return CapyColors.green;
    }
  }

  @override
  Widget build(BuildContext context) {
    final talking = s.history.isNotEmpty ||
        s.state == CapyState.listening ||
        s.state == CapyState.thinking ||
        s.state == CapyState.speaking ||
        s.state == CapyState.connecting;

    if (!talking) {
      return Center(child: SingleChildScrollView(child: widget.fallback));
    }
    _autoScroll();

    final items = <Widget>[
      for (final m in s.history)
        _AnimatedBubble(
          key: ValueKey(m.id),
          child: m.fromChild
              ? _bubble(m.text, child: true)
              : _bubble(m.text, child: false, name: s.character.name),
        ),
      if (s.state == CapyState.listening)
        _AnimatedBubble(
          key: const ValueKey('listen'),
          child: _bubble('Bạn nói đi, ${s.character.name} nghe nè!',
              child: true, placeholder: true),
        ),
      if (s.state == CapyState.thinking)
        _AnimatedBubble(
          key: const ValueKey('typing'),
          child: _bubble('…', child: false, name: s.character.name, placeholder: true),
        ),
      if (s.state == CapyState.oops)
        _AnimatedBubble(
          key: const ValueKey('oops'),
          child: _bubble('Oops! Say it again? Bạn nói to hơn một chút nhé!',
              child: false, name: s.character.name),
        ),
    ];

    final pill = _pill();
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(32),
        boxShadow: const [
          BoxShadow(color: CapyColors.cardShadow, offset: Offset(0, 6)),
        ],
      ),
      child: Column(children: [
        if (pill != null)
          Padding(
            padding: EdgeInsets.only(top: widget.compact ? 10 : 16, bottom: 4),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              decoration: BoxDecoration(
                color: _pillColor(),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(pill,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: widget.compact ? 14 : 18,
                      fontWeight: FontWeight.w800)),
            ),
          ),
        Expanded(
          child: ShaderMask(
            // Mờ dần ở mép trên: tin cũ "trôi" lên rồi biến mất.
            shaderCallback: (r) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.black, Colors.black],
              stops: [0, 0.18, 1],
            ).createShader(r),
            blendMode: BlendMode.dstIn,
            child: ListView(
              controller: _scroll,
              padding: widget.compact
                  ? const EdgeInsets.fromLTRB(14, 24, 14, 14)
                  : const EdgeInsets.fromLTRB(24, 60, 24, 24),
              children: items,
            ),
          ),
        ),
      ]),
    );
  }

  Widget _bubble(String text,
      {required bool child, String? name, bool placeholder = false}) {
    final color = child ? CapyColors.greenPale : Colors.white;
    final radius = child
        ? const BorderRadius.only(
            topLeft: Radius.circular(26),
            topRight: Radius.circular(26),
            bottomLeft: Radius.circular(26),
            bottomRight: Radius.circular(6))
        : const BorderRadius.only(
            topLeft: Radius.circular(26),
            topRight: Radius.circular(26),
            bottomRight: Radius.circular(26),
            bottomLeft: Radius.circular(6));
    return Align(
      alignment: child ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        constraints: const BoxConstraints(maxWidth: 640),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: color,
          borderRadius: radius,
          boxShadow: child
              ? null
              : const [
                  BoxShadow(color: CapyColors.cardShadow, offset: Offset(0, 4)),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(child ? 'Bạn' : (name ?? ''),
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: child ? const Color(0xFF2E6B45) : CapyColors.orangeDark)),
            const SizedBox(height: 2),
            Text(text,
                style: TextStyle(
                    fontSize: widget.compact
                        ? (placeholder ? 16 : 19)
                        : (placeholder ? 22 : 27),
                    height: 1.3,
                    fontWeight: placeholder ? FontWeight.w500 : FontWeight.w700,
                    color: child ? const Color(0xFF1F3B2A) : CapyColors.ink)),
          ],
        ),
      ),
    );
  }
}

/// Bong bóng chat xuất hiện bằng cách trượt lên và hiện dần.
class _AnimatedBubble extends StatelessWidget {
  final Widget child;
  const _AnimatedBubble({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      builder: (context, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 28), child: c),
      ),
      child: child,
    );
  }
}

/// Đường dẫn trong mã QR kích hoạt: mở console xiaozhi.me, kèm mã máy và tên
/// agent nên gắn. App SEG Admin đọc 2 tham số seg_code / seg_agent.
String activationLink(String code, String agent) => Uri.https(
      'xiaozhi.me',
      '/console/agents',
      {'seg_code': code, 'seg_agent': agent},
    ).toString();
