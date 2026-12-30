import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/exam_cards.dart';
import '../services/capy_session.dart';
import 'capy_colors.dart';

/// Lớp phủ thẻ đề (IELTS Part 2 / đề nói dài) kèm đồng hồ chuẩn bị và nói.
class CueCardOverlay extends StatefulWidget {
  final CapySession session;
  const CueCardOverlay({super.key, required this.session});

  @override
  State<CueCardOverlay> createState() => _CueCardOverlayState();
}

class _CueCardOverlayState extends State<CueCardOverlay> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String _mmss(int s) =>
      '${(s ~/ 60).toString()}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final c = s.cueCard;
    if (c == null) return const SizedBox.shrink();
    final left = c.secondsLeft;
    final total = c.phase == CuePhase.talk ? c.talkSeconds : c.prepSeconds;
    final progress =
        c.phase == CuePhase.reading ? 0.0 : (1 - left / total).clamp(0.0, 1.0);

    final (label, color) = switch (c.phase) {
      CuePhase.reading => ('${s.character.name} đang đọc đề…', CapyColors.orange),
      CuePhase.prep => ('Thời gian chuẩn bị', CapyColors.purple),
      CuePhase.talk => ('Bạn đang nói – ${s.character.name} đang nghe', CapyColors.green),
    };

    return _Dim(
      child: LayoutBuilder(builder: (context, box) {
        // Màn thấp (điện thoại nằm ngang): thẻ đề bên trái, đồng hồ bên phải.
        final short = box.maxHeight < 520;
        final big = box.maxWidth > 700 && !short;

        final cardText = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.style_rounded, color: CapyColors.orange),
              const SizedBox(width: 8),
              Text('Speaking task card',
                  style: TextStyle(
                      fontSize: big ? 18 : 14,
                      fontWeight: FontWeight.w700,
                      color: CapyColors.inkSoft)),
            ]),
            SizedBox(height: short ? 6 : 12),
            Text(c.topic,
                style: TextStyle(
                    fontSize: big ? 34 : (short ? 20 : 24),
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: CapyColors.ink)),
            if (c.points.isNotEmpty) ...[
              SizedBox(height: short ? 6 : 14),
              Text('You should say:',
                  style: TextStyle(
                      fontSize: big ? 20 : 15,
                      fontWeight: FontWeight.w700,
                      color: CapyColors.inkSoft)),
              const SizedBox(height: 4),
              for (final p in c.points)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('•  ',
                            style: TextStyle(
                                fontSize: big ? 24 : 17,
                                color: CapyColors.orange)),
                        Expanded(
                          child: Text(p,
                              style: TextStyle(
                                  fontSize: big ? 24 : 17,
                                  color: CapyColors.ink)),
                        ),
                      ]),
                ),
            ],
          ],
        );

        final controls = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: big ? 20 : 15,
                    fontWeight: FontWeight.w800,
                    color: color)),
            // Đồng hồ luôn hiện (lúc AI đọc đề: thời gian chuẩn bị sắp tới).
            Text(_mmss(left),
                  textAlign: short ? TextAlign.center : TextAlign.end,
                  style: TextStyle(
                      fontSize: big ? 44 : 38,
                      fontWeight: FontWeight.w800,
                      color: left <= 10 ? CapyColors.red : color,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 10,
                backgroundColor: CapyColors.background,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
            if (c.phase == CuePhase.talk) ...[
              const SizedBox(height: 8),
              _MicBar(level: s.micLevel),
              // Chữ chạy theo lời học viên (nhận dạng ngay trên máy).
              Builder(builder: (_) {
                final t = s.cueTranscript;
                final shown = t.length > 160 ? '…${t.substring(t.length - 160)}' : t;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    shown.isEmpty ? 'Hãy bắt đầu nói…' : shown,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 15,
                        fontStyle: FontStyle.italic,
                        color: CapyColors.inkSoft),
                  ),
                );
              }),
            ],
            const SizedBox(height: 12),
            Wrap(
              alignment: short ? WrapAlignment.center : WrapAlignment.start,
              spacing: 10,
              runSpacing: 6,
              children: [
                if (c.phase == CuePhase.reading)
                  OutlinedButton.icon(
                    onPressed: () => s.startCuePrepNow(),
                    icon: const Icon(Icons.timer_outlined),
                    label: const Text('Bắt đầu chuẩn bị'),
                  ),
                if (c.phase == CuePhase.prep)
                  FilledButton.icon(
                    style: _btn(CapyColors.green, small: short),
                    onPressed: () => s.startCueTalk(),
                    icon: const Icon(Icons.mic_rounded),
                    label: const Text('Bắt đầu nói ngay'),
                  ),
                if (c.phase == CuePhase.talk)
                  FilledButton.icon(
                    style: _btn(CapyColors.orange, small: short),
                    onPressed: () => s.finishCueTalk(),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Xong, nộp bài'),
                  ),
                if (c.phase != CuePhase.reading)
                  TextButton(
                    onPressed: () => s.cancelCue(),
                    child: const Text('Huỷ thẻ đề',
                        style: TextStyle(color: CapyColors.inkSoft)),
                  ),
              ],
            ),
          ],
        );

        return Container(
          constraints: BoxConstraints(
            maxWidth: short ? 1100 : 820,
            maxHeight: box.maxHeight - (short ? 16 : 40),
          ),
          margin: EdgeInsets.all(short ? 8 : 20),
          padding: EdgeInsets.all(big ? 32 : (short ? 14 : 20)),
          decoration: _cardDeco(),
          child: short
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: SingleChildScrollView(child: cardText)),
                    const SizedBox(width: 16),
                    SizedBox(
                      width: math.min(300, box.maxWidth * 0.34),
                      child: SingleChildScrollView(child: controls),
                    ),
                  ],
                )
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [cardText, const SizedBox(height: 22), controls],
                  ),
                ),
        );
      }),
    );
  }
}

/// Bảng điểm cuối buổi kèm mã QR.
class ReportOverlay extends StatelessWidget {
  final CapySession session;
  const ReportOverlay({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final r = session.report;
    if (r == null) return const SizedBox.shrink();
    return _Dim(
      onTapOutside: session.closeReport,
      child: LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth > 760;
        final qrSize = wide ? 220.0 : 170.0;
        final details = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.emoji_events_rounded, color: CapyColors.star, size: 32),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Kết quả luyện nói',
                    style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: CapyColors.ink)),
              ),
            ]),
            const SizedBox(height: 4),
            Text(
                [
                  if (r.student.isNotEmpty) r.student,
                  r.exam,
                  r.dateText,
                ].join('  •  '),
                style: const TextStyle(fontSize: 15, color: CapyColors.inkSoft)),
            const SizedBox(height: 14),
            for (final sc in r.scores)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(
                    child: Text(sc.criterion,
                        style: const TextStyle(fontSize: 18, color: CapyColors.ink)),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: CapyColors.greenPale,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(sc.score,
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: CapyColors.greenDark)),
                  ),
                ]),
              ),
            const Divider(height: 24),
            Row(children: [
              const Expanded(
                child: Text('Tổng kết',
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: CapyColors.ink)),
              ),
              Text(r.overall,
                  style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: CapyColors.orange)),
            ]),
            if (r.tips.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('Cần luyện thêm',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: CapyColors.inkSoft)),
              for (final t in r.tips)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('•  $t',
                      style: const TextStyle(fontSize: 16, color: CapyColors.ink)),
                ),
            ],
            const SizedBox(height: 10),
            const Text('Kết quả do AI ước lượng, mang tính tham khảo.',
                style: TextStyle(fontSize: 13, color: CapyColors.inkSoft)),
          ],
        );
        final qr = Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: CapyColors.chipBorder, width: 2),
            ),
            child: QrImageView(
              data: r.qrText,
              version: QrVersions.auto,
              size: qrSize,
              errorCorrectionLevel: QrErrorCorrectLevel.L,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: qrSize + 24,
            child: const Text('Phụ huynh quét mã để lưu kết quả',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: CapyColors.inkSoft)),
          ),
        ]);
        return Container(
          constraints: BoxConstraints(
              maxWidth: 940, maxHeight: box.maxHeight - 24),
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.fromLTRB(24, 20, 16, 20),
          decoration: _cardDeco(),
          child: Stack(children: [
            SingleChildScrollView(
              padding: const EdgeInsets.only(right: 32),
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: details),
                        const SizedBox(width: 24),
                        qr,
                      ],
                    )
                  : Column(children: [details, const SizedBox(height: 16), qr]),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                tooltip: 'Đóng',
                onPressed: session.closeReport,
                icon: const Icon(Icons.close_rounded, color: CapyColors.inkSoft),
              ),
            ),
          ]),
        );
      }),
    );
  }
}

class _Dim extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTapOutside;
  const _Dim({required this.child, this.onTapOutside});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: onTapOutside,
            child: Container(color: const Color(0x66000000)),
          ),
        ),
        Center(child: child),
      ]),
    );
  }
}

class _MicBar extends StatelessWidget {
  final double level;
  const _MicBar({required this.level});

  @override
  Widget build(BuildContext context) {
    final v = (level * 12).clamp(0.0, 1.0);
    return Row(children: [
      const Icon(Icons.mic_rounded, color: CapyColors.green),
      const SizedBox(width: 8),
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: v,
            minHeight: 8,
            backgroundColor: CapyColors.greenRing,
            valueColor: const AlwaysStoppedAnimation(CapyColors.green),
          ),
        ),
      ),
    ]);
  }
}

BoxDecoration _cardDeco() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(28),
      boxShadow: const [
        BoxShadow(color: CapyColors.cardShadow, offset: Offset(0, 8)),
        BoxShadow(color: Color(0x33000000), blurRadius: 30),
      ],
    );

ButtonStyle _btn(Color c, {bool small = false}) => FilledButton.styleFrom(
      backgroundColor: c,
      padding: EdgeInsets.symmetric(
          horizontal: small ? 14 : 22, vertical: small ? 10 : 14),
      textStyle: TextStyle(
          fontSize: small ? 15 : 18, fontWeight: FontWeight.w800),
    );

/// Đồng hồ đếm ngược nổi phía trên màn hình (AI gọi self.exam.start_timer).
class CountdownChip extends StatefulWidget {
  final CapySession session;
  const CountdownChip({super.key, required this.session});

  @override
  State<CountdownChip> createState() => _CountdownChipState();
}

class _CountdownChipState extends State<CountdownChip> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.session.countdown;
    if (c == null) return const SizedBox.shrink();
    final left = c.secondsLeft;
    final done = left <= 0;
    final urgent = left <= 10;
    final color = done
        ? CapyColors.red
        : urgent
            ? CapyColors.orange
            : CapyColors.green;
    final mmss =
        '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}';
    return Positioned(
      top: 8,
      left: 0,
      right: 0,
      child: Center(
        child: Material(
          color: Colors.white,
          elevation: 6,
          borderRadius: BorderRadius.circular(999),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: 34,
                height: 34,
                child: CircularProgressIndicator(
                  value: (left / c.totalSeconds).clamp(0.0, 1.0),
                  strokeWidth: 5,
                  backgroundColor: CapyColors.background,
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.label,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: CapyColors.inkSoft)),
                  Text(done ? 'Hết giờ!' : mmss,
                      style: TextStyle(
                          fontSize: 26,
                          height: 1.0,
                          fontWeight: FontWeight.w800,
                          color: color,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                ],
              ),
              IconButton(
                tooltip: 'Ẩn đồng hồ',
                onPressed: widget.session.stopCountdown,
                icon: const Icon(Icons.close_rounded,
                    size: 20, color: CapyColors.inkSoft),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
