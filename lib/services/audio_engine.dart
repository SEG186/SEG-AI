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

  /// Âm lượng (0..1) của đoạn giọng đang phát ra loa lúc này.
  double get currentLevel {
    final now = DateTime.now();
    while (_levels.isNotEmpty && _levels.first.end.isBefore(now)) {
      _levels.removeAt(0);
    }
    if (_levels.isEmpty || _levels.first.start.isAfter(now)) return 0;
    return _levels.first.level;
  }

  /// Các gói Opus 60 ms sẵn sàng gửi lên server.
  Stream<Uint8List> get opusFrames => _opusOut.stream;

  Future<bool> init() async {
    // Windows: không cần xin quyền micro hay cấu hình phiên âm thanh.
    if (!Platform.isAndroid && !Platform.isIOS) return true;

    final mic = await Permission.microphone.request();
    if (!mic.isGranted) return false;

    final session = await AudioSession.instance;
    await session.configure(AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
      avAudioSessionCategoryOptions:
          AVAudioSessionCategoryOptions.defaultToSpeaker |
              AVAudioSessionCategoryOptions.allowBluetooth,
      avAudioSessionMode: AVAudioSessionMode.voiceChat,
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
    return true;
  }

  // ---------------- Micro ----------------

  Future<void> startMic() async {
    if (_recording) return;
    _pending.clear();
    final stream = await _recorder.startStream(const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: AppConfig.sampleRate,
      numChannels: AppConfig.channels,
      echoCancel: true,
      noiseSuppress: true,
      autoGain: true,
      androidConfig: AndroidRecordConfig(
        audioSource: AndroidAudioSource.voiceCommunication,
      ),
      iosConfig: IosRecordConfig(manageAudioSession: false),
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
      try {
        _opusOut.add(_encoder.encode(input: pcm));
      } catch (e) {
        debugPrint('Opus encode lỗi: $e');
      }
      offset += frameBytes;
    }
    if (offset < all.length) {
      _pending.add(Uint8List.sublistView(all, offset));
    }
  }

  Future<void> stopMic() async {
    if (!_recording) return;
    _recording = false;
    await _micSub?.cancel();
    _micSub = null;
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

  Future<void> _playOne(Uint8List opus) async {
    try {
      await _ensurePlayer();
      final pcm = _decoder.decode(input: opus);
      await _player!.feed(pcm);

      final now = DateTime.now();
      final start = _playbackEndsAt.isAfter(now) ? _playbackEndsAt : now;
      _playbackEndsAt = start.add(Duration(
          microseconds: pcm.length * 1000000 ~/ AppConfig.sampleRate));
      _levels.add(_LevelSeg(start, _playbackEndsAt, _rms(pcm)));
    } catch (e) {
      debugPrint('Phát âm thanh lỗi: $e');
      await stopPlayback();
    }
  }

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
