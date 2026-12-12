import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

/// Một câu gọi (từ đánh thức) có thể chọn trong Cài đặt.
class WakePhrase {
  final String id;
  final String label; // hiện cho người dùng
  /// Các cách nói được chấp nhận, đã tách sẵn theo bộ từ (BPE) của mô hình.
  final List<String> tokens;
  const WakePhrase(this.id, this.label, this.tokens);
}

/// Danh sách câu gọi. Mỗi câu nhận cả "Hi / Hey / Hello".
/// Token được tạo bằng bpe.model của mô hình gigaspeech (sentencepiece).
const List<WakePhrase> kWakePhrases = [
  WakePhrase('nana', 'Hi Nana', [
    '▁HI ▁NA N A',
    '▁HI ▁NA ▁NA',
    '▁HE Y ▁NA N A',
    '▁HE Y ▁NA ▁NA',
    '▁HE LL O ▁NA N A',
  ]),
  WakePhrase('capy', 'Hi Capy', [
    '▁HI ▁CA P Y',
    '▁HE Y ▁CA P Y',
    '▁HE LL O ▁CA P Y',
  ]),
  WakePhrase('sunflower', 'Hi Sunflower', [
    '▁HI ▁SU N F LO W ER',
    '▁HE Y ▁SU N F LO W ER',
    '▁HE LL O ▁SU N F LO W ER',
  ]),
  WakePhrase('sunny', 'Hi Sunny', [
    '▁HI ▁SU N N Y',
    '▁HE Y ▁SU N N Y',
    '▁HE LL O ▁SU N N Y',
  ]),
];

/// Nghe liên tục ngay trên máy (không cần mạng) để bắt câu gọi
/// như "Hi Nana". Dùng mô hình nhận diện từ khoá sherpa-onnx ~5 MB.
class WakeWordService {
  sherpa.KeywordSpotter? _spotter;
  sherpa.OnlineStream? _stream;
  String _phraseId = '';
  bool get ready => _spotter != null;

  static bool _bindingsReady = false;
  static String? _modelDir;

  /// Độ nhạy: ngưỡng càng thấp càng dễ nhận (nhưng dễ nhận nhầm hơn).
  double threshold = 0.05;
  double boost = 2.0;

  Future<bool> load(String phraseId) async {
    try {
      if (!_bindingsReady) {
        sherpa.initBindings();
        _bindingsReady = true;
      }
      _modelDir ??= await _copyModel();
      final phrase = kWakePhrases.firstWhere((p) => p.id == phraseId,
          orElse: () => kWakePhrases.first);
      _free();
      final keywords =
          phrase.tokens.map((t) => '$t @${phrase.id.toUpperCase()}').join('\n');
      final dir = _modelDir!;
      _spotter = sherpa.KeywordSpotter(sherpa.KeywordSpotterConfig(
        model: sherpa.OnlineModelConfig(
          transducer: sherpa.OnlineTransducerModelConfig(
            encoder: '$dir/encoder.onnx',
            decoder: '$dir/decoder.onnx',
            joiner: '$dir/joiner.onnx',
          ),
          tokens: '$dir/tokens.txt',
          numThreads: 1,
          debug: false,
        ),
        keywordsBuf: keywords,
        keywordsBufSize: utf8.encode(keywords).length,
        keywordsScore: boost,
        keywordsThreshold: threshold,
      ));
      _stream = _spotter!.createStream();
      _phraseId = phrase.id;
      return true;
    } catch (e) {
      debugPrint('Không tải được mô hình từ đánh thức: $e');
      _free();
      return false;
    }
  }

  String get phraseId => _phraseId;

  /// Đưa 16 kHz PCM vào; trả về true khi vừa nghe thấy câu gọi.
  bool feed(Int16List pcm) {
    final sp = _spotter, st = _stream;
    if (sp == null || st == null) return false;
    final f = Float32List(pcm.length);
    for (var i = 0; i < pcm.length; i++) {
      f[i] = pcm[i] / 32768.0;
    }
    st.acceptWaveform(samples: f, sampleRate: 16000);
    var hit = false;
    while (sp.isReady(st)) {
      sp.decode(st);
      if (sp.getResult(st).keyword.isNotEmpty) {
        hit = true;
        sp.reset(st);
      }
    }
    return hit;
  }

  /// Xoá phần âm thanh đã nghe (sau một cuộc trò chuyện).
  void clear() {
    final sp = _spotter, st = _stream;
    if (sp != null && st != null) sp.reset(st);
  }

  void _free() {
    _stream?.free();
    _stream = null;
    _spotter?.free();
    _spotter = null;
  }

  void dispose() => _free();

  /// Mô hình phải nằm trong thư mục thật trên máy (không đọc trực tiếp từ
  /// asset được), nên chép ra thư mục tạm một lần.
  static Future<String> _copyModel() async {
    final dir = Directory('${Directory.systemTemp.path}/seg_ai_kws_v1');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    for (final name in [
      'encoder.onnx',
      'decoder.onnx',
      'joiner.onnx',
      'tokens.txt'
    ]) {
      final f = File('${dir.path}/$name');
      final data = await rootBundle.load('assets/kws/$name');
      if (!f.existsSync() || f.lengthSync() != data.lengthInBytes) {
        await f.writeAsBytes(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            flush: true);
      }
    }
    return dir.path;
  }
}
