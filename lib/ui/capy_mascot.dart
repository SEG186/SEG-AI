import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/character.dart';
import '../services/capy_session.dart';
import 'capy_colors.dart';

/// Capy với chuyển động nhẹ: nhún nhảy khi chờ, lắc lư khi nói,
/// vòng xanh "thở" khi đang nghe.
class CapyMascot extends StatefulWidget {
  final Character character;
  final CapyFace face;
  final CapyState state;
  final double size;

  const CapyMascot({
    super.key,
    required this.character,
    required this.face,
    required this.state,
    required this.size,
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

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final listening = widget.state == CapyState.listening ||
        widget.state == CapyState.connecting;
    final speaking = widget.state == CapyState.speaking;

    return SizedBox(
      width: size,
      height: size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = _c.value * 2 * math.pi;
          double dy;
          double angle = 0;
          double scale = 1;
          if (speaking) {
            dy = math.sin(t * 4) * size * 0.012;
            angle = math.sin(t * 2) * 0.03;
          } else if (listening) {
            dy = 0;
            scale = 1 + math.sin(t * 2) * 0.012;
          } else {
            dy = math.sin(t) * size * 0.02;
          }
          final ring = 1 + (math.sin(t * 2) + 1) * 0.03;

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
              Transform.translate(
                offset: Offset(0, dy),
                child: Transform.rotate(
                  angle: angle,
                  child: Transform.scale(scale: scale, child: child),
                ),
              ),
            ],
          );
        },
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: ScaleTransition(
              scale: Tween(begin: 0.94, end: 1.0).animate(anim),
              child: child,
            ),
          ),
          child: Image.asset(
            widget.character.assetFor(widget.face),
            key: ValueKey(widget.character.assetFor(widget.face)),
            height: size * 0.86,
            fit: BoxFit.contain,
            gaplessPlayback: true,
          ),
        ),
      ),
    );
  }
}
