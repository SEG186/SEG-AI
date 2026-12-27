import 'dart:async';
import 'dart:math' as math;
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_pcm_player/flutter_pcm_player.dart';
import 'package:mp_audio_stream/mp_audio_stream.dart';
import 'package:opus_dart/opus_dart.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../config.dart';

/// Thu âm từ micro (mã hoá Opus) và phát giọng Capy (giải mã Opus).
///
/// Chạy kiểu "bán song công": khi Capy nói thì tắt micro, khi bé nói thì
/// Capy im. Cách này tránh được việc micro thu lại tiếng loa ở quầy lễ tân.
class AudioEngine {
  final AudioRecorder _recorder = AudioRecorder();
  StreamSubscription<Uint8List>? _micSub;
  final _opusOut = StreamController<Uint8List>.broadcast();

  late final SimpleOpusEncoder _encoder = SimpleOpusEncoder(
    sampleRate: AppConfig.sampleRate,
    channels: AppConfig.channels,
    application: Application.voip,
  );
  // Máy phát PCM chạy ở 16 kHz; Opus tự đổi tần số khi giải mã.
  late final SimpleOpusDecoder _decoder = SimpleOpusDecoder(
    sampleRate: AppConfig.sampleRate,
    channels: AppConfig.channels,
  );

  _PcmOut? _player;
  final BytesBuilder _pending = BytesBuilder(copy: false);

  bool _recording = false;
  bool get isRecording => _recording;

  // Ước lượng thời điểm loa phát xong câu cuối.
  DateTime _playbackEndsAt = DateTime.fromMillisecondsSinceEpoch(0);

  // Âm lượng từng đoạn đang chờ phát, để nhép miệng đúng lúc.
  final List<_LevelSeg> _levels = [];

  /// Âm lượng (0..1) của giọng Capy phát ra loa tại thời điểm [t].
  /// Mỗi gói 60 ms được chia nhỏ thành đoạn 20 ms để miệng nhép mịn hơn.
  double levelAt(DateTime t) {
    final keepFrom = t.subtract(const Duration(seconds: 2));
    while (_levels.isNotEmpty && _levels.first.end.isBefore(keepFrom)) {
      _levels.removeAt(0);
    }
    for (final seg in _levels) {
      if (seg.start.isAfter(t)) break;
      if (!seg.end.isBefore(t)) return seg.level;
    }
    return 0;
  }

  /// Âm lượng hiện tại của giọng Capy (không bù độ trễ loa).
  double get currentLevel => levelAt(DateTime.now());

  /// Âm lượng micro (0..1) của gói gần nhất – để vòng "đang nghe" phập phồng.
  double micLevel = 0;

  /// Nhận từng gói PCM 60 ms (dùng cho nghe câu gọi "Hi Nana").
  void Function(Int16List pcm)? onPcm;

  /// Chỉ mã hoá Opus khi đang gửi giọng bé lên server.
  bool sendToServer = false;

  /// Các gói Opus 60 ms sẵn sàng gửi lên server.
  Stream<Uint8List> get opusFrames => _opusOut.stream;

  Future<bool> init() async {
    // Windows: không cần xin quyền micro hay cấu hình phiên âm thanh.
    if (!Platform.isAndroid && !Platform.isIOS) return true;

    final mic = await Permission.microphone.request();
    if (!mic.isGranted) return false;

    await _configureSession();
    return true;
  }

  /// Phiên âm thanh: vừa phát vừa thu. Trên iOS, trình phát PCM có thể đổi
  /// phiên sang chỉ-phát sau khi AI nói, làm micro câm — nên gọi lại trước
  /// mỗi lần bật micro.
  Future<void> _configureSession() async {
    final session = await AudioSession.instance;
    await session.configure(AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
      avAudioSessionCategoryOptions:
          AVAudioSessionCategoryOptions.defaultToSpeaker |
              AVAudioSessionCategoryOptions.allowBluetooth,
      // iOS: chế độ quay video → dùng micro cạnh camera sau (giống app
      // Camera). Micro đàm thoại ở cạnh trên của vài iPad cũ bị yếu/hỏng,
      // và app nói-nghe luân phiên nên không cần khử vọng của voiceChat.
      avAudioSessionMode: Platform.isIOS
          ? AVAudioSessionMode.videoRecording
          : AVAudioSessionMode.voiceChat,
      androidAudioAttributes: const AndroidAudioAttributes(
        contentType: AndroidAudioContentType.speech,
        usage: AndroidAudioUsage.voiceCommunication,
      ),
      androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
      androidWillPauseWhenDucked: false,
    ));
    if (Platform.isIOS) {
      await session.setActive(true);
    }
  }

  // ---------------- Micro ----------------

  Future<void> startMic() async {
    if (_recording) return;
    _pending.clear();
    // iOS: bật lại phiên thu âm (trình phát có thể đã chuyển sang chỉ-phát).
    // Bỏ xử lý giọng nói của AVAudioEngine: trên iPad đời cũ nó làm micro
    // rất nhỏ hoặc câm; app nói/nghe luân phiên nên không cần khử vọng.
    final ios = Platform.isIOS;
    if (ios) {
      try {
        await _configureSession();
      } catch (e) {
        debugPrint('Phiên âm thanh lỗi: $e');
      }
    }
    final stream = await _recorder.startStream(RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: AppConfig.sampleRate,
      numChannels: AppConfig.channels,
      echoCancel: !ios,
      noiseSuppress: !ios,
      autoGain: !ios,
      androidConfig: const AndroidRecordConfig(
        audioSource: AndroidAudioSource.voiceCommunication,
      ),
      iosConfig: const IosRecordConfig(manageAudioSession: false),
    ));
    _recording = true;
    _micSub = stream.listen(_onPcm, onError: (e) {
      debugPrint('Mic lỗi: $e');
    });
  }

  void _onPcm(Uint8List chunk) {
    _pending.add(chunk);
    final frameBytes = AppConfig.samplesPerFrame * 2;
    if (_pending.length < frameBytes) return;

    final all = _pending.takeBytes();
    var offset = 0;
    while (all.length - offset >= frameBytes) {
      final frame = ByteData.sublistView(all, offset, offset + frameBytes);
      final pcm = Int16List(AppConfig.samplesPerFrame);
      for (var i = 0; i < pcm.length; i++) {
        pcm[i] = frame.getInt16(i * 2, Endian.little);
      }
      micLevel = _rms(pcm);
      onPcm?.call(pcm);
      if (sendToServer) {
        try {
          _opusOut.add(_encoder.encode(input: pcm));
        } catch (e) {
          debugPrint('Opus encode lỗi: $e');
        }
      }
      offset += frameBytes;
    }
    if (offset < all.length) {
      _pending.add(Uint8List.sublistView(all, offset));
    }
  }

  Future<void> stopMic() async {
    sendToServer = false;
    if (!_recording) return;
    _recording = false;
    await _micSub?.cancel();
    _micSub = null;
    micLevel = 0;
    try {
      await _recorder.stop();
    } catch (_) {}
    _pending.clear();
  }

  // ---------------- Loa ----------------

  Future<void> _ensurePlayer() async {
    if (_player != null) return;
    final _PcmOut p = (Platform.isAndroid || Platform.isIOS)
        ? _MobilePcmOut()
        : _DesktopPcmOut();
    await p.start();
    _player = p;
  }

  Future<void> _playChain = Future.value();
  int _playEpoch = 0;

  /// Phát lần lượt từng gói, không chen nhau (tránh tạo 2 máy phát).
  Future<void> playOpus(Uint8List opus) {
    final epoch = _playEpoch;
    _playChain = _playChain.then((_) async {
      if (epoch != _playEpoch) return; // đã bị ngắt
      await _playOne(opus);
    });
    return _playChain;
  }

  /// Phát âm thanh PCM 16 kHz có sẵn (hiệu ứng, giọng nhại), cũng có
  /// nhép miệng như giọng AI.
  Future<void> playPcm(Int16List pcm) {
    final epoch = _playEpoch;
    _playChain = _playChain.then((_) async {
      if (epoch != _playEpoch) return;
      await _playDecoded(pcm);
    });
    return _playChain;
  }

  Future<void> _playOne(Uint8List opus) async {
    final Int16List pcm;
    try {
      pcm = _decoder.decode(input: opus);
    } catch (e) {
      debugPrint('Giải mã Opus lỗi: $e');
      return;
    }
    await _playDecoded(pcm);
  }

  Future<void> _playDecoded(Int16List pcm) async {
    try {
      await _ensurePlayer();
      await _player!.feed(pcm);

      final now = DateTime.now();
      var t = _playbackEndsAt.isAfter(now) ? _playbackEndsAt : now;
      const sub = AppConfig.sampleRate ~/ 50; // 20 ms
      for (var i = 0; i < pcm.length; i += sub) {
        final n = math.min(sub, pcm.length - i);
        final end =
            t.add(Duration(microseconds: n * 1000000 ~/ AppConfig.sampleRate));
        _levels.add(_LevelSeg(t, end, _rms(Int16List.sublistView(pcm, i, i + n))));
        t = end;
      }
      _playbackEndsAt = t;
    } catch (e) {
      debugPrint('Phát âm thanh lỗi: $e');
      await stopPlayback();
    }
  }

  /// Loa đang phát (hoặc vừa phát xong dưới 0,4 giây).
  bool get isPlaying => _playbackEndsAt
      .isAfter(DateTime.now().subtract(const Duration(milliseconds: 400)));

  /// Chờ loa phát hết phần âm thanh còn trong bộ đệm.
  Future<void> waitPlaybackDone() async {
    final left = _playbackEndsAt.difference(DateTime.now());
    if (left > Duration.zero) {
      await Future.delayed(left + const Duration(milliseconds: 250));
    }
  }

  Future<void> stopPlayback() async {
    _playEpoch++;
    final p = _player;
    _player = null;
    _playbackEndsAt = DateTime.fromMillisecondsSinceEpoch(0);
    _levels.clear();
    if (p != null) {
      try {
        await p.stop();
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    await stopMic();
    await stopPlayback();
    await _opusOut.close();
    _recorder.dispose();
  }
}

/// Đầu ra loa: mỗi nền tảng dùng một thư viện phát PCM khác nhau.
abstract class _PcmOut {
  Future<void> start();
  Future<void> feed(Int16List pcm);
  Future<void> stop();
}

/// Android / iOS: flutter_pcm_player (đã chạy ổn trên xiaozhi-android-client).
class _MobilePcmOut implements _PcmOut {
  final FlutterPcmPlayer _p = FlutterPcmPlayer();

  @override
  Future<void> start() async {
    await _p.initialize();
    await _p.play();
  }

  @override
  Future<void> feed(Int16List pcm) async {
    final bytes = Uint8List(pcm.length * 2);
    final bd = ByteData.view(bytes.buffer);
    for (var i = 0; i < pcm.length; i++) {
      bd.setInt16(i * 2, pcm[i], Endian.little);
    }
    await _p.feed(bytes);
  }

  @override
  Future<void> stop() async {
    await _p.stop();
  }
}

/// Windows (và máy tính nói chung): mp_audio_stream, nhận mẫu float -1..1.
class _DesktopPcmOut implements _PcmOut {
  final AudioStream _s = getAudioStream();

  @override
  Future<void> start() async {
    // Bộ đệm 60 giây: server gửi giọng nhanh hơn tốc độ phát,
    // bộ đệm đầy thì phần dư bị bỏ nên cần đủ lớn cho một câu trả lời.
    _s.init(
      bufferMilliSec: 60000,
      waitingBufferMilliSec: 120,
      channels: AppConfig.channels,
      sampleRate: AppConfig.sampleRate,
    );
    _s.resume();
  }

  @override
  Future<void> feed(Int16List pcm) async {
    final f = Float32List(pcm.length);
    for (var i = 0; i < pcm.length; i++) {
      f[i] = pcm[i] / 32768.0;
    }
    _s.push(f);
  }

  @override
  Future<void> stop() async => _s.uninit();
}

class _LevelSeg {
  final DateTime start;
  final DateTime end;
  final double level;
  _LevelSeg(this.start, this.end, this.level);
}

double _rms(Int16List pcm) {
  if (pcm.isEmpty) return 0;
  var sum = 0.0;
  for (final v in pcm) {
    final f = v / 32768.0;
    sum += f * f;
  }
  return math.sqrt(sum / pcm.length);
}
