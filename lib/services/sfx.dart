import 'dart:math' as math;
import 'dart:typed_data';

/// Hiệu ứng âm thanh tự tạo bằng toán (không cần file âm thanh):
/// "ui da", cười khúc khích, "boing", lấp lánh, vút gió.
/// Tất cả là PCM 16 kHz mono để phát qua cùng loa với giọng nhân vật.
class Sfx {
  static const int sr = 16000;
  static final _rng = math.Random();

  static Int16List _toPcm(Float64List x, {double gain = 0.55}) {
    var peak = 1e-9;
    for (final v in x) {
      peak = math.max(peak, v.abs());
    }
    final out = Int16List(x.length);
    for (var i = 0; i < x.length; i++) {
      out[i] = (x[i] / peak * gain * 32767).round().clamp(-32768, 32767).toInt();
    }
    return out;
  }

  /// Âm "nguyên âm" có cao độ f0 thay đổi theo thời gian: tổng các hoạ âm,
  /// nhấn mạnh vùng formant [formant] để nghe giống giọng người hoạt hình.
  static void _voice(Float64List buf, int start, int n,
      double Function(double t) f0, double formant,
      {double attack = 0.01, double release = 0.04}) {
    var phase = 0.0;
    for (var i = 0; i < n && start + i < buf.length; i++) {
      final t = i / sr;
      final dur = n / sr;
      final double env = math.min(1.0, t / attack) *
          ((dur - t) / release).clamp(0.0, 1.0).toDouble();
      final f = f0(t);
      phase += 2 * math.pi * f / sr;
      var v = 0.0;
      for (var h = 1; h <= 8; h++) {
        final fh = f * h;
        final w = math.exp(-math.pow((fh - formant) / 700, 2)) + 0.25 / h;
        v += w * math.sin(phase * h);
      }
      buf[start + i] += v * env;
    }
  }

  /// "Ui da!" – tiếng kêu ngắn trượt xuống.
  static Int16List ouch() {
    final n = (sr * 0.42).round();
    final b = Float64List(n);
    _voice(b, 0, (sr * 0.12).round(), (t) => 520 + 200 * t / 0.12, 900);
    _voice(b, (sr * 0.12).round(), (sr * 0.3).round(),
        (t) => 700 - 380 * t / 0.3, 750,
        release: 0.12);
    return _toPcm(b);
  }

  /// Cười khúc khích "hi hi hi hi" – các tiếng ngắn cao dần rồi thấp.
  static Int16List giggle() {
    const syl = 6;
    final n = (sr * (syl * 0.13 + 0.1)).round();
    final b = Float64List(n);
    for (var k = 0; k < syl; k++) {
      final base = 820 - k * 40.0 + _rng.nextDouble() * 30;
      _voice(b, (sr * k * 0.13).round(), (sr * 0.085).round(),
          (t) => base + 120 * math.sin(t * 60), 1400,
          attack: 0.008, release: 0.03);
    }
    return _toPcm(b, gain: 0.5);
  }

  /// "Boing" – lò xo nảy.
  static Int16List boing() {
    final n = (sr * 0.55).round();
    final b = Float64List(n);
    var phase = 0.0;
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      final f = 180 + 260 * (1 - math.exp(-t * 9)) +
          60 * math.sin(2 * math.pi * 14 * t) * math.exp(-t * 4);
      phase += 2 * math.pi * f / sr;
      b[i] = (math.sin(phase) + 0.3 * math.sin(2 * phase)) *
          math.exp(-t * 5) *
          math.min(1.0, t / 0.005);
    }
    return _toPcm(b, gain: 0.45);
  }

  /// Lấp lánh – 4 tiếng chuông nhỏ đi lên.
  static Int16List sparkle() {
    final n = (sr * 0.7).round();
    final b = Float64List(n);
    const notes = [1568.0, 1976.0, 2349.0, 3136.0];
    for (var k = 0; k < notes.length; k++) {
      final st = (sr * k * 0.08).round();
      for (var i = 0; st + i < n; i++) {
        final t = i / sr;
        b[st + i] += (math.sin(2 * math.pi * notes[k] * t) +
                0.4 * math.sin(2 * math.pi * notes[k] * 2.01 * t)) *
            math.exp(-t * 9);
      }
    }
    return _toPcm(b, gain: 0.35);
  }

  /// Vút gió khi bị vuốt.
  static Int16List whoosh() {
    final n = (sr * 0.45).round();
    final b = Float64List(n);
    var y = 0.0;
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      final a = 0.04 + 0.35 * math.sin(math.pi * t / 0.45); // bộ lọc mở rồi đóng
      y += a * ((_rng.nextDouble() * 2 - 1) - y);
      b[i] = y * math.sin(math.pi * t / 0.45);
    }
    return _toPcm(b, gain: 0.5);
  }

  /// "Yay!" – reo lên khi được khen hoặc chạm liên tục.
  static Int16List yay() {
    final n = (sr * 0.5).round();
    final b = Float64List(n);
    _voice(b, 0, n, (t) => 480 + 420 * math.min(1.0, t / 0.18), 1100,
        release: 0.15);
    return _toPcm(b);
  }

  /// Ngáp khi bị đánh thức.
  static Int16List yawn() {
    final n = (sr * 0.9).round();
    final b = Float64List(n);
    _voice(b, 0, n, (t) => 380 + 160 * math.sin(math.pi * t / 0.9), 650,
        attack: 0.1, release: 0.3);
    return _toPcm(b, gain: 0.45);
  }

  /// Đổi giọng thành giọng "chuột chít" như Talking Tom: phát nhanh hơn
  /// [factor] lần nên giọng cao hơn.
  static Int16List chipmunk(Int16List input, {double factor = 1.5}) {
    final n = (input.length / factor).floor();
    final out = Int16List(n);
    for (var i = 0; i < n; i++) {
      final x = i * factor;
      final j = x.floor();
      final frac = x - j;
      final a = input[j];
      final c = j + 1 < input.length ? input[j + 1] : a;
      out[i] = (a + (c - a) * frac).round();
    }
    return out;
  }
}
