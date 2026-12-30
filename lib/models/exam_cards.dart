/// Thẻ đề IELTS Part 2 (cue card) hoặc đề nói dài KET/PET hiện trên màn hình.
enum CuePhase { reading, prep, talk }

class CueCard {
  final String topic;
  final List<String> points;
  final int prepSeconds;
  final int talkSeconds;
  CuePhase phase = CuePhase.reading;

  /// Thời điểm kết thúc giai đoạn hiện tại (chuẩn bị / nói).
  DateTime? endsAt;

  /// Lúc bắt đầu phần nói (để báo AI học viên đã nói bao lâu).
  DateTime? talkStartedAt;

  CueCard({
    required this.topic,
    required this.points,
    this.prepSeconds = 60,
    this.talkSeconds = 120,
  });

  int get secondsLeft {
    final e = endsAt;
    if (e == null) return phase == CuePhase.talk ? talkSeconds : prepSeconds;
    final s = e.difference(DateTime.now()).inMilliseconds / 1000;
    return s <= 0 ? 0 : s.ceil();
  }
}

/// Một dòng điểm: tiêu chí và điểm (band / mức).
class ScoreItem {
  final String criterion;
  final String score;
  const ScoreItem(this.criterion, this.score);
}

/// Bảng điểm cuối buổi, có mã QR cho phụ huynh quét lưu lại.
class ReportCard {
  final String student;
  final String exam;
  final List<ScoreItem> scores;
  final String overall;
  final List<String> tips;
  final DateTime at;

  ReportCard({
    required this.student,
    required this.exam,
    required this.scores,
    required this.overall,
    required this.tips,
  }) : at = DateTime.now();

  String get dateText {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(at.day)}/${two(at.month)}/${at.year} ${two(at.hour)}:${two(at.minute)}';
  }

  /// Nội dung trong mã QR (chữ thường, điện thoại nào quét cũng đọc được).
  String get qrText {
    final b = StringBuffer()
      ..writeln('TRUNG TÂM ANH NGỮ HƯỚNG DƯƠNG (SEG)')
      ..writeln('Kết quả luyện nói với AI - $dateText')
      ..writeln('Học viên: ${student.isEmpty ? '-' : student}')
      ..writeln('Bài: $exam');
    for (final s in scores) {
      b.writeln('- ${s.criterion}: ${s.score}');
    }
    b.writeln('Tổng: $overall');
    if (tips.isNotEmpty) {
      b.writeln('Cần luyện thêm:');
      for (final t in tips) {
        b.writeln('* $t');
      }
    }
    b.write('Kết quả do AI ước lượng, mang tính tham khảo.');
    final s = b.toString();
    // Giới hạn để mã QR không quá dày, dễ quét.
    return s.length > 900 ? '${s.substring(0, 897)}...' : s;
  }
}

/// Đồng hồ đếm ngược chung cho phần thi có giới hạn thời gian.
class Countdown {
  final String label;
  final int totalSeconds;
  final DateTime endsAt;

  Countdown({required this.label, required this.totalSeconds})
      : endsAt = DateTime.now().add(Duration(seconds: totalSeconds));

  int get secondsLeft {
    final s = endsAt.difference(DateTime.now()).inMilliseconds / 1000;
    return s <= 0 ? 0 : s.ceil();
  }
}
