import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

/// Nhận dạng giọng nói tiếng Anh ngay trên máy (offline, sherpa-onnx zipformer
/// 20M, ~44 MB). Dùng cho bài nói dài (IELTS Part 2, PET Part 2): server
/// xiaozhi.me hay cắt / ngắt kết nối khi một lượt nghe kéo dài 1–2 phút, nên
/// app tự chép bài nói thành chữ rồi gửi cả bài cho AI một lần.
class LocalAsr {
  sherpa.OnlineRecognizer? _rec;
  sherpa.OnlineStream? _stream;
  final List<String> _done = [];
  String _partial = '';

  static bool _bindingsReady = false;
  static String? _modelDir;
  Future<bool>? _loading;

  bool get ready => _rec != null;

  /// Chữ đã nhận được tới giờ (để hiện lên màn hình).
  String get text {
    final parts = [..._done, if (_partial.isNotEmpty) _partial];
    return parts.join(' ').toLowerCase();
  }

  int get wordCount =>
      text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

  /// Tải mô hình (chỉ lần đầu, ~1–2 giây). Gọi sớm khi thẻ đề vừa hiện.
  Future<bool> load() => _loading ??= _load();

  Future<bool> _load() async {
    try {
      if (!_bindingsReady) {
        sherpa.initBindings();
        _bindingsReady = true;
      }
      _modelDir ??= await _copyModel();
      final dir = _modelDir!;
      _rec = sherpa.OnlineRecognizer(sherpa.OnlineRecognizerConfig(
        model: sherpa.OnlineModelConfig(
          transducer: sherpa.OnlineTransducerModelConfig(
            encoder: '$dir/encoder.onnx',
            decoder: '$dir/decoder.onnx',
            joiner: '$dir/joiner.onnx',
          ),
          tokens: '$dir/tokens.txt',
          numThreads: 2,
          debug: false,
        ),
        enableEndpoint: true,
        rule1MinTrailingSilence: 2.4,
        rule2MinTrailingSilence: 1.0,
        rule3MinUtteranceLength: 300,
      ));
      return true;
    } catch (e) {
      debugPrint('Không tải được mô hình nhận dạng giọng nói: $e');
      _rec = null;
      _loading = null;
      return false;
    }
  }

  /// Bắt đầu một bài nói mới.
  void start() {
    final r = _rec;
    if (r == null) return;
    _stream?.free();
    _stream = r.createStream();
    _done.clear();
    _partial = '';
  }

  /// Đưa 16 kHz PCM vào.
  void feed(Int16List pcm) {
    final r = _rec, st = _stream;
    if (r == null || st == null) return;
    final f = Float32List(pcm.length);
    for (var i = 0; i < pcm.length; i++) {
      f[i] = pcm[i] / 32768.0;
    }
    st.acceptWaveform(samples: f, sampleRate: 16000);
    while (r.isReady(st)) {
      r.decode(st);
    }
    _partial = r.getResult(st).text.trim();
    if (r.isEndpoint(st)) {
      if (_partial.isNotEmpty) _done.add(_partial);
      _partial = '';
      r.reset(st);
    }
  }

  /// Kết thúc bài nói, trả về toàn bộ chữ (viết thường).
  String finish() {
    final r = _rec, st = _stream;
    if (r != null && st != null) {
      st.inputFinished();
      while (r.isReady(st)) {
        r.decode(st);
      }
      final last = r.getResult(st).text.trim();
      if (last.isNotEmpty) _done.add(last);
      _partial = '';
      st.free();
      _stream = null;
    }
    return _done.join(' ').toLowerCase().trim();
  }

  void dispose() {
    _stream?.free();
    _stream = null;
    _rec?.free();
    _rec = null;
  }

  static Future<String> _copyModel() async {
    final dir = Directory('${Directory.systemTemp.path}/seg_ai_asr_v1');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    for (final name in [
      'encoder.onnx',
      'decoder.onnx',
      'joiner.onnx',
      'tokens.txt'
    ]) {
      final f = File('${dir.path}/$name');
      final data = await rootBundle.load('assets/asr/$name');
      if (!f.existsSync() || f.lengthSync() != data.lengthInBytes) {
        await f.writeAsBytes(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            flush: true);
      }
    }
    return dir.path;
  }
}
