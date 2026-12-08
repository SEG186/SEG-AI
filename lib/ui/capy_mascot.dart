import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models/character.dart';
import '../services/capy_session.dart';
import 'capy_colors.dart';

/// Nhân vật đại diện "sống": mỗi khung hình (60 lần/giây) tính lại
/// chuyển động từ trạng thái hội thoại và âm lượng giọng nói.
///
/// - Đang nói: miệng mở dần theo âm lượng (pha trộn 2 hình khép/mở),
///   thân nhún và co giãn theo nhịp giọng; lúc ngắt nghỉ giữa câu thì
///   thể hiện cảm xúc của câu trả lời.
/// - Khen bé: nhảy lên, tiếp đất có độ nảy, pháo giấy bung ra.
/// - Đang nghe: nghiêng người về phía bé, vòng xanh phập phồng theo micro.
/// - Đang nghĩ: nghiêng đầu qua lại chậm rãi.
/// - Chờ: thở, đung đưa, thỉnh thoảng nhún nhảy. Ngủ: thở chậm + Zzz.
class CapyMascot extends StatefulWidget {
  final CapySession session;
  final double size;

  const CapyMascot({super.key, required this.session, required this.size});

  @override
  State<CapyMascot> createState() => _CapyMascotState();
}

/// Một chiếc pháo giấy.
class _Confetti {
  Offset p;
  Offset v;
  double rot;
  final double spin;
  final Color color;
  double life = 1;
  _Confetti(this.p, this.v, this.rot, this.spin, this.color);
}

class _CapyMascotState extends State<CapyMascot>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _t = 0; // giây

  // Âm lượng đã làm mượt.
  double _voice = 0;
  double _mic = 0;
  double _lastVoiceAt = -10;

  // Các đại lượng chuyển động (đuổi theo mục tiêu cho mượt).
  double _rot = 0, _lean = 0, _scaleX = 1, _scaleY = 1, _dy = 0;

  // Nhảy: độ cao (px, âm là lên trên) và vận tốc.
  double _jumpY = 0, _jumpV = 0, _squash = 0;
  int _seenBurst = 0;

  // Nhún nhảy ngẫu nhiên khi chờ.
  double _nextHopAt = 6;
  final _rng = math.Random();

  final List<_Confetti> _confetti = [];

  CapySession get s => widget.session;

  @override
  void initState() {
    super.initState();
    _seenBurst = s.burstId;
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    _t += dt;
    _step(dt);
    setState(() {});
  }

  // ---------------- Tính chuyển động ----------------

  double _approach(double x, double target, double speed, double dt) =>
      x + (target - x) * (1 - math.exp(-speed * dt));

  void _step(double dt) {
    final size = widget.size;
    final st = s.state;

    // Âm lượng: lên nhanh, xuống chậm hơn để miệng không giật.
    final v = st == CapyState.speaking ? s.voiceLevel : 0.0;
    _voice = _approach(_voice, v, v > _voice ? 35 : 14, dt);
    if (_voice > 0.012) _lastVoiceAt = _t;
    final m = st == CapyState.listening ? s.micLevel : 0.0;
    _mic = _approach(_mic, m, m > _mic ? 25 : 6, dt);

    // Khen bé: nhảy lên + pháo giấy.
    if (s.burstId != _seenBurst) {
      _seenBurst = s.burstId;
      if (s.burstFace == CapyFace.anMung) {
        _jumpV = -math.sqrt(2 * size * 5 * size * 0.09); // cao ~9% kích thước
        _spawnConfetti(size);
      }
    }
    final g = size * 5;
    if (_jumpY < 0 || _jumpV < 0) {
      _jumpV += g * dt;
      _jumpY += _jumpV * dt;
      if (_jumpY >= 0) {
        _jumpY = 0;
        _squash = 0.07; // tiếp đất
        _jumpV = 0;
      }
    }
    _squash = _approach(_squash, 0, 9, dt);

    // Nhún nhẹ ngẫu nhiên khi chờ (không ngủ).
    if (st == CapyState.idle && !s.sleeping && _t > _nextHopAt) {
      _jumpV = -math.sqrt(2 * g * size * 0.035);
      _nextHopAt = _t + 6 + _rng.nextDouble() * 6;
    }

    // Mục tiêu theo trạng thái.
    var tRot = 0.0, tLean = 0.0, tSX = 1.0, tSY = 1.0, tDy = 0.0;
    final breathe = math.sin(_t * 2 * math.pi / 3.2);
    switch (st) {
      case CapyState.speaking:
        final ev = (_voice * 12).clamp(0.0, 1.0);
        tDy = -ev * size * 0.025;
        tSY = 1 + ev * 0.035;
        tSX = 1 - ev * 0.018;
        tRot = math.sin(_t * 1.7) * 0.025 + math.sin(_t * 4.3) * ev * 0.012;
        final accent = s.speechAccent;
        if (_inPause && (accent == CapyFace.buon || accent == CapyFace.loLang)) {
          tSY = 0.985;
          tDy = size * 0.01;
        }
        break;
      case CapyState.listening:
      case CapyState.connecting:
        final em = (_mic * 10).clamp(0.0, 1.0);
        tLean = 0.03;
        tSX = 1.02 + em * 0.02;
        tSY = 1.02 + em * 0.02 + breathe * 0.006;
        tRot = 0.02 + math.sin(_t * 1.3) * 0.01;
        break;
      case CapyState.thinking:
        tRot = math.sin(_t * 2 * math.pi / 2.6) * 0.045;
        tDy = math.sin(_t * 2 * math.pi / 1.3) * size * 0.006;
        tSY = 1 + breathe * 0.008;
        break;
      case CapyState.oops:
      case CapyState.offline:
      case CapyState.noMic:
        tSY = 0.985 + breathe * 0.006;
        tDy = size * 0.012;
        tRot = math.sin(_t * 2) * 0.02;
        break;
      default:
        if (s.sleeping) {
          final b = math.sin(_t * 2 * math.pi / 4.5);
          tSY = 1 + b * 0.018;
          tSX = 1 - b * 0.008;
          tRot = -0.04;
        } else {
          tSY = 1 + breathe * 0.012;
          tSX = 1 - breathe * 0.006;
          tRot = math.sin(_t * 2 * math.pi / 5) * 0.03;
          tDy = math.sin(_t * 2 * math.pi / 2.5) * size * 0.006;
        }
    }
    _rot = _approach(_rot, tRot, 8, dt);
    _lean = _approach(_lean, tLean, 6, dt);
    _scaleX = _approach(_scaleX, tSX, 14, dt);
    _scaleY = _approach(_scaleY, tSY, 14, dt);
    _dy = _approach(_dy, tDy, 14, dt);

    // Pháo giấy rơi.
    for (final c in _confetti) {
      c.v = Offset(c.v.dx * (1 - 0.8 * dt), c.v.dy + size * 1.4 * dt);
      c.p += c.v * dt;
      c.rot += c.spin * dt;
      c.life -= dt / 1.8;
    }
    _confetti.removeWhere((c) => c.life <= 0);
  }

  bool get _inPause => _t - _lastVoiceAt > 0.35;

  void _spawnConfetti(double size) {
    const colors = [
      Color(0xFFE53935),
      Color(0xFF1E88E5),
      Color(0xFFFDD835),
      Color(0xFF43A047),
      Color(0xFFFB8C00),
      Color(0xFF8E24AA),
    ];
    for (var i = 0; i < 46; i++) {
      final a = -math.pi / 2 + (_rng.nextDouble() - 0.5) * math.pi * 1.1;
      final sp = size * (0.9 + _rng.nextDouble() * 1.0);
      _confetti.add(_Confetti(
        Offset(size / 2, size * 0.35),
        Offset(math.cos(a) * sp, math.sin(a) * sp),
        _rng.nextDouble() * math.pi,
        (_rng.nextDouble() - 0.5) * 12,
        colors[i % colors.length],
      ));
    }
  }

  // ---------------- Chọn hình ----------------

  /// Hình hiển thị lúc này. Trả về null nghĩa là đang nhép miệng.
  CapyFace? _faceNow() {
    final st = s.state;
    final ch = s.character;
    final burst = s.burstFace;
    if (burst != null && DateTime.now().isBefore(s.burstUntil)) return burst;
    if (st != CapyState.speaking) return s.face;

    if (ch.canLipSync) {
      if (!_inPause) return null; // đang phát ra tiếng: nhép miệng
      final accent = s.speechAccent;
      // Ngừng giữa câu: thể hiện cảm xúc; không có thì khép miệng mỉm cười
      // (null = hình nhép miệng với miệng khép, không đổi tư thế).
      return accent;
    }
    // Nhân vật không có cặp hình nhép miệng.
    return s.speechAccent ?? CapyFace.cuoiLon;
  }

  // ---------------- Vẽ ----------------

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final ch = s.character;
    final imgH = size * 0.9;
    final listening =
        s.state == CapyState.listening || s.state == CapyState.connecting;

    final face = _faceNow();
    Widget picture;
    if (face == null && ch.canLipSync) {
      // Miệng mở dần theo âm lượng: chồng hình miệng mở lên hình miệng khép.
      final x = ((_voice - 0.012) / 0.05).clamp(0.0, 1.0);
      final open = x * x * (3 - 2 * x); // smoothstep
      picture = Stack(
        key: ValueKey('lip-${ch.id}'),
        alignment: Alignment.bottomCenter,
        children: [
          Image.asset(ch.assetFor(CapyFace.noiKhep),
              height: imgH, fit: BoxFit.contain, gaplessPlayback: true),
          Opacity(
            opacity: open,
            child: Image.asset(ch.assetFor(CapyFace.noiMo),
                height: imgH, fit: BoxFit.contain, gaplessPlayback: true),
          ),
        ],
      );
    } else {
      final asset = ch.assetFor(face ?? CapyFace.cuoiLon);
      picture = Image.asset(asset,
          key: ValueKey(asset),
          height: imgH,
          fit: BoxFit.contain,
          gaplessPlayback: true);
    }

    final lift = (-_jumpY + -_dy).clamp(0.0, size); // độ cao so với mặt đất
    final shadowScale = (1 - lift / (size * 0.25)).clamp(0.5, 1.0);
    final ring = 1 + math.sin(_t * 2 * math.pi / 1.6) * 0.02 + _mic * 3;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // Vòng xanh "đang nghe" phập phồng theo giọng bé.
          AnimatedOpacity(
            opacity: listening ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            child: Transform.scale(
              scale: ring.clamp(1.0, 1.25),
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
          // Bóng dưới chân: nhỏ lại khi nhân vật nhảy lên.
          Positioned(
            bottom: size * 0.035,
            child: Transform.scale(
              scale: shadowScale,
              child: Container(
                width: size * 0.42,
                height: size * 0.05,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(size),
                  gradient: RadialGradient(colors: [
                    Colors.black.withValues(alpha: 0.14 * shadowScale),
                    Colors.black.withValues(alpha: 0),
                  ]),
                ),
              ),
            ),
          ),
          // Nhân vật: mọi biến dạng lấy điểm tựa ở chân.
          Positioned.fill(
            child: Transform.translate(
              offset: Offset(_lean * size, _dy + _jumpY),
              child: Transform(
                alignment: Alignment.bottomCenter,
                transform: Matrix4.identity()
                  ..rotateZ(_rot)
                  ..scale(_scaleX + _squash * 0.8, _scaleY - _squash, 1.0),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: ScaleTransition(
                        alignment: Alignment.bottomCenter,
                        scale: Tween(begin: 0.97, end: 1.0).animate(anim),
                        child: child,
                      ),
                    ),
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.bottomCenter,
                      children: [...previous, if (current != null) current],
                    ),
                    child: picture,
                  ),
                ),
              ),
            ),
          ),
          if (s.sleeping)
            Positioned(
              top: size * 0.04,
              right: size * 0.16,
              child: _Zzz(t: _t, size: size),
            ),
          if (_confetti.isNotEmpty)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _ConfettiPainter(_confetti, size)),
              ),
            ),
        ],
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final List<_Confetti> items;
  final double size;
  _ConfettiPainter(this.items, this.size);

  @override
  void paint(Canvas canvas, Size s) {
    final w = size * 0.022, h = size * 0.012;
    for (final c in items) {
      final paint = Paint()
        ..color = c.color.withValues(alpha: c.life.clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(c.p.dx, c.p.dy);
      canvas.rotate(c.rot);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: w, height: h),
            Radius.circular(h / 3)),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => true;
}

/// Chữ "Zzz" bay lên khi nhân vật ngủ.
class _Zzz extends StatelessWidget {
  final double t;
  final double size;
  const _Zzz({required this.t, required this.size});

  @override
  Widget build(BuildContext context) {
    final base = (t / 2.4) % 1.0;
    return SizedBox(
      width: size * 0.25,
      height: size * 0.3,
      child: Stack(
        children: List.generate(3, (i) {
          final phase = (base + i / 3) % 1.0;
          return Positioned(
            left: phase * size * 0.12,
            bottom: phase * size * 0.22,
            child: Opacity(
              opacity: math.sin(phase * math.pi).clamp(0.0, 1.0),
              child: Text(
                'z',
                style: TextStyle(
                  fontSize: size * (0.045 + phase * 0.04),
                  fontWeight: FontWeight.w800,
                  color: CapyColors.inkSoft,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
