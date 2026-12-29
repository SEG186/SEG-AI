import 'dart:async';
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
        final big = box.maxWidth > 700;
        return Container(
          constraints: const BoxConstraints(maxWidth: 820),
          margin: const EdgeInsets.all(20),
          padding: EdgeInsets.all(big ? 32 : 20),
          decoration: _cardDeco(),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.style_rounded, color: CapyColors.orange),
                  const SizedBox(width: 8),
                  Text('Speaking task card',
                      style: TextStyle(
                          fontSize: big ? 18 : 15,
                          fontWeight: FontWeight.w700,
                          color: CapyColors.inkSoft)),
                ]),
                const SizedBox(height: 12),
                Text(c.topic,
                    style: TextStyle(
                        fontSize: big ? 34 : 24,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        color: CapyColors.ink)),
                if (c.points.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text('You should say:',
                      style: TextStyle(
                          fontSize: big ? 20 : 16,
                          fontWeight: FontWeight.w700,
                          color: CapyColors.inkSoft)),
                  const SizedBox(height: 6),
                  for (final p in c.points)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('•  ',
                                style: TextStyle(
                                    fontSize: big ? 24 : 18,
                                    color: CapyColors.orange)),
                            Expanded(
                              child: Text(p,
                                  style: TextStyle(
                                      fontSize: big ? 24 : 18,
                                      color: CapyColors.ink)),
                            ),
                          ]),
                    ),
                ],
                const SizedBox(height: 22),
                Row(children: [
                  Expanded(
                    child: Text(label,
                        style: TextStyle(
                            fontSize: big ? 20 : 16,
                            fontWeight: FontWeight.w800,
                            color: color)),
                  ),
                  if (c.phase != CuePhase.reading)
                    Text(_mmss(left),
                        style: TextStyle(
                            fontSize: big ? 44 : 32,
                            fontWeight: FontWeight.w800,
                            color: left <= 10 ? CapyColors.red : color,
                            fontFeatures: const [FontFeature.tabularFigures()])),
                ]),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 12,
                    backgroundColor: CapyColors.background,
                    valueColor: AlwaysStoppedAnimation(color),
                  ),
                ),
                if (c.phase == CuePhase.talk) ...[
                  const SizedBox(height: 10),
                  _MicBar(level: s.micLevel),
                ],
                const SizedBox(height: 18),
                Wrap(spacing: 12, runSpacing: 10, children: [
                  if (c.phase == CuePhase.prep)
                    FilledButton.icon(
                      style: _btn(CapyColors.green),
                      onPressed: () => s.startCueTalk(),
                      icon: const Icon(Icons.mic_rounded),
                      label: const Text('Bắt đầu nói ngay'),
                    ),
                  if (c.phase == CuePhase.talk)
                    FilledButton.icon(
                      style: _btn(CapyColors.orange),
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
                ]),
              ],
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
          constraints: const BoxConstraints(maxWidth: 940),
          margin: const EdgeInsets.all(20),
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

ButtonStyle _btn(Color c) => FilledButton.styleFrom(
      backgroundColor: c,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
    );
