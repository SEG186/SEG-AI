import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/character.dart';
import '../services/capy_session.dart';
import 'capy_colors.dart';

/// Nhân vật với chuyển động nhẹ: nhún nhảy khi chờ, lắc lư và nhép miệng
/// khi nói, vòng xanh "thở" khi đang nghe, thở chậm khi ngủ.
class CapyMascot extends StatefulWidget {
  final Character character;
  final CapyFace face;
  final CapyState state;
  final double size;
  final bool sleeping;

  /// Hỏi xem lúc này giọng có đang phát đủ to để mở miệng không.
  final bool Function()? mouthOpen;

  const CapyMascot({
    super.key,
    required this.character,
    required this.face,
    required this.state,
    required this.size,
    this.sleeping = false,
    this.mouthOpen,
  });

  @override
  State<CapyMascot> createState() => _CapyMascotState();
}

class _CapyMascotState extends State<CapyMascot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  // Nhép miệng: giữ trạng thái miệng tối thiểu ~90 ms để khỏi giật.
  bool _open = false;
  DateTime _lastFlip = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool get _lipSync =>
      widget.state == CapyState.speaking &&
      widget.face == CapyFace.noiMo &&
      widget.character.canLipSync &&
      widget.mouthOpen != null;

  bool _mouthNow() {
    final want = widget.mouthOpen!();
    final now = DateTime.now();
    if (want != _open &&
        now.difference(_lastFlip) > const Duration(milliseconds: 90)) {
      _open = want;
      _lastFlip = now;
    }
    return _open;
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final listening = widget.state == CapyState.listening ||
        widget.state == CapyState.connecting;
    final speaking = widget.state == CapyState.speaking;
    final imgH = size * 0.9;

    return SizedBox(
      width: size,
      height: size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value * 2 * math.pi;
          double dy;
          double angle = 0;
          double scale = 1;
          if (speaking) {
            dy = math.sin(t * 4) * size * 0.008;
            angle = math.sin(t * 2) * 0.02;
          } else if (listening) {
            dy = 0;
            scale = 1 + math.sin(t * 2) * 0.012;
          } else if (widget.sleeping) {
            dy = 0;
            scale = 1 + math.sin(t) * 0.01; // thở chậm
          } else {
            dy = math.sin(t) * size * 0.02;
          }
          final ring = 1 + (math.sin(t * 2) + 1) * 0.03;

          Widget picture;
          if (_lipSync) {
            // Hai hình chồng lên nhau, bật/tắt hình miệng mở tức thì.
            final open = _mouthNow();
            picture = Stack(
              key: const ValueKey('lipsync'),
              alignment: Alignment.center,
              children: [
                Image.asset(widget.character.assetFor(CapyFace.noiKhep),
                    height: imgH, fit: BoxFit.contain, gaplessPlayback: true),
                Opacity(
                  opacity: open ? 1 : 0,
                  child: Image.asset(
                      widget.character.assetFor(CapyFace.noiMo),
                      height: imgH,
                      fit: BoxFit.contain,
                      gaplessPlayback: true),
                ),
              ],
            );
          } else {
            final asset = widget.character.assetFor(widget.face);
            picture = Image.asset(
              asset,
              key: ValueKey(asset),
              height: imgH,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            );
          }

          return Stack(
            alignment: Alignment.center,
            children: [
              AnimatedOpacity(
                opacity: listening ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                child: Transform.scale(
                  scale: ring,
                  child: Container(
                    width: size * 0.92,
                    height: size * 0.92,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: CapyColors.greenRing,
                      boxShadow: [
                        BoxShadow(
                          color: CapyColors.green.withValues(alpha: 0.12),
                          spreadRadius: size * 0.04,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Bóng mờ dưới chân cho nhân vật khỏi "lơ lửng".
              Positioned(
                bottom: size * 0.04,
                child: Container(
                  width: size * 0.42,
                  height: size * 0.05,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(size),
                    gradient: RadialGradient(colors: [
                      Colors.black.withValues(alpha: 0.13),
                      Colors.black.withValues(alpha: 0),
                    ]),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, dy),
                child: Transform.rotate(
                  angle: angle,
                  child: Transform.scale(
                    scale: scale,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(
                          scale: Tween(begin: 0.96, end: 1.0).animate(anim),
                          child: child,
                        ),
                      ),
                      child: picture,
                    ),
                  ),
                ),
              ),
              if (widget.sleeping)
                Positioned(
                  top: size * 0.06,
                  right: size * 0.18,
                  child: _Zzz(t: _c.value, size: size),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Chữ "Zzz" bay lên khi Capy ngủ.
class _Zzz extends StatelessWidget {
  final double t;
  final double size;
  const _Zzz({required this.t, required this.size});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(3, (i) {
        final phase = (t + i / 3) % 1.0;
        return Opacity(
          opacity: (1 - phase).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(phase * 12, -phase * 18),
            child: Text(
              'z',
              style: TextStyle(
                fontSize: size * (0.05 + i * 0.025),
                fontWeight: FontWeight.w800,
                color: CapyColors.inkSoft,
              ),
            ),
          ),
        );
      }).reversed.toList(),
    );
  }
}
