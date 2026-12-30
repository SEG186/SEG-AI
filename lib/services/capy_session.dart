import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/io.dart';

import '../config.dart';
import '../models/character.dart';
import '../models/exam_cards.dart';
import '../models/mission.dart';
import 'audio_engine.dart';
import 'device_identity.dart';
import 'local_asr.dart';
import 'music_library.dart';
import 'ota_client.dart';
import 'sfx.dart';
import 'wake_word.dart';

/// Các màn hình (trạng thái) của Capy.
enum CapyState {
  starting, // đang khởi động
  activation, // cần nhập mã kích hoạt trên xiaozhi.me
  idle, // màn hình chờ
  connecting, // đang mở kết nối
  listening, // đang nghe bé nói
  thinking, // chờ AI trả lời
  speaking, // Capy đang nói
  oops, // chưa nghe rõ
  offline, // mất mạng / lỗi server
  noMic, // chưa cấp quyền micro
}

/// Bộ não của app: nói chuyện với server Xiaozhi và quyết định Capy
/// đang ở trạng thái nào, mang biểu cảm gì.
/// Các kiểu chạm vào nhân vật (như Talking Tom).
enum PokeKind { head, belly, feet, pet, swipeLeft, swipeRight, combo, wakeUp }

/// Một câu trong lịch sử trò chuyện (hiện trong khung chat trên PC).
class ChatMsg {
  final int id;
  final bool fromChild;
  String text;
  ChatMsg(this.id, this.fromChild, this.text);
}

class CapySession extends ChangeNotifier {
  final AudioEngine _audio = AudioEngine();
  final WakeWordService _wake = WakeWordService();

  /// Gọi bằng giọng nói ("Hi Nana") ở màn hình chờ.
  bool wakeEnabled = true;
  String wakePhraseId = 'nana';
  bool _waking = false;

  /// Câu gọi đang dùng, để hiện lên màn hình ("Hi Nana").
  String get wakeLabel => kWakePhrases
      .firstWhere((p) => p.id == wakePhraseId, orElse: () => kWakePhrases.first)
      .label;

  /// Đang nghe câu gọi (có mô hình và đã bật).
  bool get wakeActive => wakeEnabled && _wake.ready && !parrot;

  /// Nhiệm vụ chạy ngay trên máy: nhại giọng (không cần server AI).
  bool get parrot => mission.local;

  // ---- Chạm vào nhân vật ----
  /// Lời nhân vật bật ra khi bị chạm ("Ouch!", "Hee hee!").
  String reactionText = '';
  PokeKind? reactionKind;
  int reactionId = 0;
  DateTime _lastPoke = DateTime.fromMillisecondsSinceEpoch(0);

  // ---- Nhại giọng ----
  final List<Int16List> _pre = [];
  final List<Int16List> _rec = [];
  bool _capturing = false;
  int _loud = 0, _quiet = 0;
  double _noise = 0.01;
  DeviceIdentity? identity;
  OtaClient? _ota;
  OtaResult? _otaResult;

  Character character = kCharacters.first;
  Mission mission = kMissions.first;

  CapyState state = CapyState.starting;
  CapyFace face = CapyFace.chao;
  String childText = '';
  String capyText = '';
  String? activationCode;
  String? errorText;
  int stars = 0;

  /// Lịch sử cuộc trò chuyện hiện tại (xoá khi về màn hình chờ).
  final List<ChatMsg> history = [];
  int _msgId = 0;
  bool _replyOpen = false;

  void _addMsg(bool fromChild, String text) {
    history.add(ChatMsg(_msgId++, fromChild, text));
    if (history.length > 40) history.removeAt(0);
  }

  /// Capy đang ngủ gật ở màn hình chờ.
  bool sleeping = false;
  Timer? _sleepTimer;
  Timer? _flashTimer;

  /// Cảm xúc của câu trả lời hiện tại (AI gửi về). Nhân vật thể hiện
  /// cảm xúc này lúc ngắt nghỉ giữa các câu; còn lúc phát ra tiếng thì
  /// luôn nhép miệng.
  CapyFace? speechAccent;

  /// Biểu cảm "bùng nổ" ngắn (ăn mừng khi khen bé). Mỗi lần mới tăng
  /// [burstId] để nhân vật biết mà nhảy lên.
  CapyFace? burstFace;
  DateTime burstUntil = DateTime.fromMillisecondsSinceEpoch(0);
  int burstId = 0;

  /// Bù độ trễ của loa (ms) và độ nhạy nhép miệng – chỉnh trong Cài đặt.
  int lipLatencyMs = AppConfig.lipLatencyMs;
  double lipSensitivity = 1.0;

  IOWebSocketChannel? _ws;
  StreamSubscription? _wsSub;
  StreamSubscription<Uint8List>? _micSub;
  String _sessionId = '';
  Completer<void>? _helloWait;
  Timer? _listenTimer;
  Timer? _oopsTimer;
  String _emotion = '';
  bool _disposed = false;
  bool _closingOnPurpose = false;
  int _ttsGeneration = 0;
  int _prepGen = 0;

  /// Nhạc trên NAS, phát khi AI gọi công cụ self.music.play.
  final MusicLibrary music = MusicLibrary();
  Track? _pendingTrack;
  Timer? _pendingTimer;
  bool get playingMusic => music.playing;

  /// Thẻ đề IELTS Part 2 / đề nói dài đang hiện (AI gọi self.exam.show_cue_card).
  CueCard? cueCard;
  Timer? _cueTimer;

  /// Bảng điểm cuối buổi (AI gọi self.exam.show_report).
  ReportCard? report;
  Timer? _reportTimer;

  bool get examMission => mission.id == 'speaking' || mission.id == 'ielts';

  /// Đồng hồ đếm ngược trên màn hình cho phần thi có giới hạn thời gian
  /// (AI gọi self.exam.start_timer).
  Countdown? countdown;
  Timer? _countdownTimer;

  void _startCountdown(String label, int seconds) {
    _countdownTimer?.cancel();
    final c = Countdown(label: label, totalSeconds: seconds);
    countdown = c;
    notifyListeners();
    _countdownTimer = Timer(Duration(seconds: seconds + 4), () {
      if (identical(countdown, c)) {
        countdown = null;
        notifyListeners();
      }
    });
  }

  void stopCountdown() {
    _countdownTimer?.cancel();
    countdown = null;
    notifyListeners();
  }
  String? get musicTitle => music.nowPlaying?.title;

  // ================= Khởi động & kích hoạt =================

  Future<void> start() async {
    final (charId, missionId) = await AppPrefs.load();
    final (lat, sens) = await AppPrefs.loadLipSync();
    lipLatencyMs = lat ?? AppConfig.lipLatencyMs;
    lipSensitivity = sens ?? 1.0;
    character = kCharacters.firstWhere((c) => c.id == charId,
        orElse: () => kCharacters.first);
    mission = kMissions.firstWhere((m) => m.id == missionId,
        orElse: () => kMissions.first);
    identity = await DeviceIdentity.load(mission.id);
    _ota = OtaClient(identity!);
    await music.load();
    music.onStopped = () {
      if (_disposed) return;
      if (state == CapyState.idle) face = CapyFace.chao;
      _armSleep();
      notifyListeners();
    };
    final micOk = await _audio.init();
    if (!micOk) {
      _set(CapyState.noMic, CapyFace.loLang);
      return;
    }
    _micSub = _audio.opusFrames.listen((frame) {
      if (state == CapyState.listening) _ws?.sink.add(frame);
    });
    _audio.onPcm = _onPcmFrame;
    final (we, wp) = await AppPrefs.loadWake();
    wakeEnabled = we ?? true;
    wakePhraseId = wp ?? 'nana';
    if (wakeEnabled) await _wake.load(wakePhraseId);
    if (parrot) {
      _set(CapyState.idle, CapyFace.chao);
    } else {
      await _prepareServer();
    }
  }

  // ================= Gọi bằng giọng nói =================

  void _onPcmFrame(Int16List pcm) {
    if (_cueRecording) {
      _asr.feed(pcm);
      return;
    }
    if (parrot) {
      _parrotFeed(pcm);
      return;
    }
    if (!wakeActive || _waking) return;
    if (state != CapyState.idle && state != CapyState.oops) return;
    if (_wake.feed(pcm)) _onWake();
  }

  Future<void> _onWake() async {
    _waking = true;
    try {
      _oopsTimer?.cancel();
      wake();
      await _beginConversation(fromWake: true);
    } finally {
      _waking = false;
    }
  }

  /// Bật mic để nghe câu gọi khi đang ở màn hình chờ.
  void _armWakeMic() {
    if (!wakeActive && !parrot) return;
    _wake.clear();
    unawaited(_audio.startMic());
  }

  Future<void> setWake({bool? enabled, String? phraseId}) async {
    if (enabled != null) wakeEnabled = enabled;
    if (phraseId != null) wakePhraseId = phraseId;
    await AppPrefs.saveWake(wakeEnabled, wakePhraseId);
    if (wakeEnabled && (!_wake.ready || _wake.phraseId != wakePhraseId)) {
      await _wake.load(wakePhraseId);
    }
    if (state == CapyState.idle || state == CapyState.oops) {
      if (wakeActive) {
        _armWakeMic();
      } else {
        await _audio.stopMic();
      }
    }
    notifyListeners();
  }

  /// Dùng sau khi đổi địa chỉ server hoặc đặt lại mã máy trong Cài đặt.
  Future<void> reconfigure() async {
    await endConversation();
    if (parrot) {
      _prepGen++; // dừng các vòng hỏi server đang chạy
      activationCode = null;
      _set(CapyState.idle, CapyFace.chao);
      return;
    }
    identity = await DeviceIdentity.load(mission.id);
    _ota = OtaClient(identity!);
    _otaResult = null;
    _set(CapyState.starting, CapyFace.chao);
    await _prepareServer();
  }

  /// Đổi giao diện nhân vật (chỉ đổi hình và tên, không đổi AI).
  Future<void> setCharacter(Character c) async {
    character = c;
    wake();
    await AppPrefs.saveCharacter(c.id);
    notifyListeners();
  }

  /// Đổi nhiệm vụ = chuyển sang mã máy (agent) của nhiệm vụ đó.
  Future<void> setMission(Mission m) async {
    if (m.id == mission.id) return;
    mission = m;
    await AppPrefs.saveMission(m.id);
    if (state == CapyState.noMic) {
      notifyListeners();
      return;
    }
    await reconfigure();
    if (!parrot) return;
    _armWakeMic();
  }

  /// Prompt gợi ý của nhiệm vụ hiện tại, đã điền tên nhân vật.
  String get missionPrompt =>
      mission.suggestedPrompt.replaceAll('{name}', character.name);

  Future<void> retryMic() async {
    final ok = await _audio.init();
    if (ok) {
      _micSub ??= _audio.opusFrames.listen((frame) {
        if (state == CapyState.listening) _ws?.sink.add(frame);
      });
      await _prepareServer();
    }
  }

  /// Hỏi server OTA cho tới khi có địa chỉ WebSocket và máy đã kích hoạt.
  Future<void> _prepareServer() async {
    final gen = ++_prepGen;
    while (!_disposed && gen == _prepGen) {
      try {
        _otaResult = await _ota!.fetch();
        if (gen != _prepGen) return;
        if (_otaResult!.needsActivation) {
          await _waitForActivation(_otaResult!.activationCode!, gen);
          continue; // hỏi lại OTA để lấy địa chỉ mới
        }
        if (_otaResult!.websocketUrl == null) {
          throw Exception('Server không trả về địa chỉ WebSocket');
        }
        activationCode = null;
        errorText = null;
        _set(CapyState.idle, CapyFace.chao);
        return;
      } catch (e) {
        if (gen != _prepGen) return;
        errorText = 'Không kết nối được server: $e';
        _set(CapyState.offline, CapyFace.loLang);
        await Future.delayed(const Duration(seconds: 8));
      }
    }
  }

  Future<void> _waitForActivation(String code, int gen) async {
    activationCode = code;
    _set(CapyState.activation, CapyFace.ngacNhien);
    var tries = 0;
    while (!_disposed && gen == _prepGen) {
      await Future.delayed(const Duration(seconds: 3));
      tries++;
      try {
        if (await _ota!.checkActivated()) return;
        // Thỉnh thoảng hỏi lại OTA: có server không dùng bước /activate.
        if (tries % 10 == 0) {
          final r = await _ota!.fetch();
          if (!r.needsActivation) return;
          if (r.activationCode != activationCode) {
            activationCode = r.activationCode;
            notifyListeners();
          }
        }
      } catch (_) {
        // mạng chập chờn: thử tiếp
      }
    }
  }

  // ================= Nút bấm chính =================

  /// Bé bấm nút to giữa màn hình.
  Future<void> onMainButton() async {
    if (parrot && state != CapyState.noMic) {
      wake();
      return;
    }
    switch (state) {
      case CapyState.idle:
      case CapyState.oops:
        await _beginConversation();
        break;
      case CapyState.offline:
        if (_otaResult?.websocketUrl == null) {
          await _prepareServer();
        } else {
          await _beginConversation();
        }
        break;
      case CapyState.listening:
      case CapyState.thinking:
      case CapyState.connecting:
        await endConversation();
        break;
      case CapyState.speaking:
        await _interruptAndListen();
        break;
      case CapyState.noMic:
        await retryMic();
        break;
      case CapyState.starting:
      case CapyState.activation:
        break;
    }
  }

  // ================= Cuộc trò chuyện =================

  Future<void> _beginConversation({bool fromWake = false}) async {
    _oopsTimer?.cancel();
    // Bé gọi / bấm nút khi đang mở nhạc: tắt nhạc để nói chuyện.
    _pendingTrack = null;
    _pendingTimer?.cancel();
    if (music.playing) await music.stop();
    if (_ws == null) {
      _set(CapyState.connecting, CapyFace.binhThuong);
      final ok = await _connect();
      if (!ok) {
        errorText = '${character.name} mất kết nối mạng';
        _set(CapyState.offline, CapyFace.loLang);
        // Hỏi lại OTA (có thể token đã hết hạn); xong sẽ tự về màn hình chờ.
        _otaResult = null;
        unawaited(_prepareServer());
        return;
      }
    }
    if (fromWake) {
      // Báo server là bé vừa gọi tên: AI sẽ chào lại, rồi app tự nghe tiếp.
      _sendJson({
        'session_id': _sessionId,
        'type': 'listen',
        'state': 'detect',
        'text': wakeLabel.toLowerCase(),
      });
    }
    await _startListening();
  }

  Future<bool> _connect() async {
    final r = _otaResult;
    if (r?.websocketUrl == null) return false;
    try {
      _closingOnPurpose = false;
      final ws = IOWebSocketChannel.connect(
        Uri.parse(r!.websocketUrl!),
        headers: {
          'Authorization':
              'Bearer ${r.websocketToken.isEmpty ? 'test-token' : r.websocketToken}',
          'Protocol-Version': '1',
          'Device-Id': identity!.deviceId,
          'Client-Id': identity!.clientId,
        },
        connectTimeout: const Duration(seconds: 10),
        // Giữ kết nối sống khi im lặng lâu (vd. 1 phút chuẩn bị IELTS Part 2).
        pingInterval: const Duration(seconds: 15),
      );
      await ws.ready;
      _ws = ws;
      _helloWait = Completer<void>();
      _wsSub = ws.stream.listen(_onWsMessage,
          onDone: _onWsClosed, onError: (_) => _onWsClosed());
      ws.sink.add(jsonEncode({
        'type': 'hello',
        'version': 1,
        'transport': 'websocket',
        // Báo server là app có công cụ riêng (MCP): phát nhạc từ NAS.
        'features': {'mcp': true},
        'audio_params': {
          'format': 'opus',
          'sample_rate': AppConfig.sampleRate,
          'channels': AppConfig.channels,
          'frame_duration': AppConfig.frameDurationMs,
        },
      }));
      await _helloWait!.future.timeout(const Duration(seconds: 10));
      return true;
    } catch (e) {
      debugPrint('Kết nối WebSocket lỗi: $e');
      await _closeWs();
      return false;
    }
  }

  Future<void> _startListening() async {
    childText = '';
    capyText = '';
    _emotion = '';
    speechAccent = null;
    burstFace = null;
    _sendJson({
      'session_id': _sessionId,
      'type': 'listen',
      'state': 'start',
      'mode': 'auto',
    });
    await _audio.startMic();
    _audio.sendToServer = true;
    _set(CapyState.listening, CapyFace.binhThuong);
    _listenTimer?.cancel();
    _listenTimer = Timer(AppConfig.listenTimeout, _onListenTimeout);
  }

  Future<void> _onListenTimeout() async {
    if (state != CapyState.listening) return;
    await _audio.stopMic();
    _sendJson({'session_id': _sessionId, 'type': 'listen', 'state': 'stop'});
    _set(CapyState.oops, CapyFace.loLang);
    _oopsTimer?.cancel();
    _oopsTimer = Timer(AppConfig.oopsDuration, () {
      if (state == CapyState.oops) endConversation();
    });
  }

  Future<void> _interruptAndListen() async {
    _ttsGeneration++;
    _sendJson({'session_id': _sessionId, 'type': 'abort'});
    await _audio.stopPlayback();
    await _startListening();
  }

  /// Kết thúc, đóng kết nối và quay về màn hình chờ.
  Future<void> endConversation() async {
    _listenTimer?.cancel();
    _oopsTimer?.cancel();
    _cueTimer?.cancel();
    cueCard = null;
    if (_cueRecording) {
      _cueRecording = false;
      _asr.finish();
    }
    _countdownTimer?.cancel();
    countdown = null;
    _ttsGeneration++;
    await _audio.stopMic();
    await _audio.stopPlayback();
    await _closeWs();
    stars = 0;
    history.clear();
    _replyOpen = false;
    childText = '';
    capyText = '';
    if (state != CapyState.activation && state != CapyState.noMic) {
      _set(CapyState.idle, CapyFace.chao);
    }
  }

  // ================= Tin nhắn từ server =================

  void _onWsMessage(dynamic msg) {
    if (msg is List<int>) {
      if (state == CapyState.speaking || state == CapyState.thinking) {
        _audio.playOpus(Uint8List.fromList(msg));
      }
      return;
    }
    if (msg is! String) return;
    Map<String, dynamic> data;
    try {
      data = jsonDecode(msg) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final sid = data['session_id'];
    if (sid is String && sid.isNotEmpty) _sessionId = sid;

    switch (data['type']) {
      case 'hello':
        if (_helloWait != null && !_helloWait!.isCompleted) {
          _helloWait!.complete();
        }
        break;
      case 'stt':
        final text = (data['text'] ?? '').toString().trim();
        if (text.isEmpty) break;
        _listenTimer?.cancel();
        childText = text;
        _addMsg(true, text);
        _replyOpen = false;
        _audio.stopMic();
        _set(CapyState.thinking, CapyFace.suyNghi);
        break;
      case 'llm':
        _emotion = (data['emotion'] ?? '').toString();
        speechAccent = _emotionFace(_emotion);
        notifyListeners();
        break;
      case 'tts':
        _onTts(data);
        break;
      case 'mcp':
        final payload = data['payload'];
        if (payload is Map) {
          unawaited(_onMcp(Map<String, dynamic>.from(payload)));
        }
        break;
    }
  }

  // ================= Công cụ cho AI (MCP): phát nhạc =================

  static const _musicTools = [
    {
      'name': 'self.music.play',
      'description':
          'Play a song from the English center music library (on the NAS). '
              'Use this whenever the user asks to play, listen to or sing a song, '
              'nursery rhyme or music. Argument "query": the song title or key '
              'words exactly as the user said (any language). Use an empty query '
              'for a random song. The music starts right after you finish '
              'speaking, so only say one short sentence like "OK, here it is!".',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'query': {
            'type': 'string',
            'description': 'Song title or keywords, empty for random',
          },
        },
      },
    },
    {
      'name': 'self.music.list',
      'description':
          'List some song titles available in the music library, to suggest '
              'songs to the user.',
      'inputSchema': {'type': 'object', 'properties': {}},
    },
    {
      'name': 'self.music.stop',
      'description': 'Stop the music that is playing.',
      'inputSchema': {'type': 'object', 'properties': {}},
    },
  ];

  static const _examTools = [
    {
      'name': 'self.exam.show_cue_card',
      'description':
          'Show a speaking task card on the screen with a preparation timer, then '
              'record the student long turn automatically. Use it for IELTS Part 2 '
              '(and for a PET long turn). After calling it, read the topic and '
              'points aloud and say the student has one minute to prepare. Do NOT '
              'ask the student to say ready: the app counts down, then records up '
              'to two minutes and sends you the answer.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'topic': {
            'type': 'string',
            'description': 'The task, e.g. "Describe a place you like to visit."',
          },
          'points': {
            'type': 'array',
            'items': {'type': 'string'},
            'description': 'The prompts, e.g. "where it is", "when you went"',
          },
          'prep_seconds': {
            'type': 'integer',
            'description': 'Preparation time, default 60',
          },
          'talk_seconds': {
            'type': 'integer',
            'description': 'Maximum speaking time, default 120',
          },
        },
        'required': ['topic', 'points'],
      },
    },
    {
      'name': 'self.exam.show_report',
      'description':
          'Show the final score report on the screen with a QR code that parents '
              'can scan to save the result. Call it at the end of a mock test or '
              'when the student asks for a score. Then only say a short, warm '
              'summary in two or three sentences: do not read every score aloud.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'student': {'type': 'string', 'description': 'Student name'},
          'exam': {
            'type': 'string',
            'description': 'e.g. "IELTS Speaking mock test", "PET Speaking practice"',
          },
          'scores': {
            'type': 'array',
            'description': 'One item per criterion',
            'items': {
              'type': 'object',
              'properties': {
                'criterion': {'type': 'string'},
                'score': {
                  'type': 'string',
                  'description': 'Band like 6.0, or Good / Fair / Needs work',
                },
              },
              'required': ['criterion', 'score'],
            },
          },
          'overall': {
            'type': 'string',
            'description': 'Overall band or result, e.g. "6.0" or "Pass with Merit"',
          },
          'tips': {
            'type': 'array',
            'items': {'type': 'string'},
            'description': 'Three short things to practise',
          },
        },
        'required': ['exam', 'scores', 'overall'],
      },
    },
  ];

  static const _timerTool = {
    'name': 'self.exam.start_timer',
    'description':
        'Show a countdown clock on the screen. Call it EVERY time you give the '
            'student a time limit, e.g. a 2-minute discussion in KET Part 2 or '
            'PET Part 3, or the whole of IELTS Part 3. Not needed for '
            'self.exam.show_cue_card, which has its own clock.',
    'inputSchema': {
      'type': 'object',
      'properties': {
        'seconds': {'type': 'integer', 'description': 'Length in seconds'},
        'label': {
          'type': 'string',
          'description': 'Short label, e.g. "PET Part 3 discussion"',
        },
      },
      'required': ['seconds'],
    },
  };

  List<Map<String, dynamic>> get _activeTools => [
        if (music.configured) ..._musicTools,
        if (examMission) ..._examTools,
        if (examMission) _timerTool,
      ];

  Future<void> _onMcp(Map<String, dynamic> req) async {
    final id = req['id'];
    final method = (req['method'] ?? '').toString();
    if (id == null || method.startsWith('notifications/')) return;
    final params = req['params'] is Map
        ? Map<String, dynamic>.from(req['params'] as Map)
        : <String, dynamic>{};

    void reply(Map<String, dynamic> result) => _sendJson({
          'session_id': _sessionId,
          'type': 'mcp',
          'payload': {'jsonrpc': '2.0', 'id': id, 'result': result},
        });
    void fail(int code, String message) => _sendJson({
          'session_id': _sessionId,
          'type': 'mcp',
          'payload': {
            'jsonrpc': '2.0',
            'id': id,
            'error': {'code': code, 'message': message},
          },
        });
    Map<String, dynamic> text(String t, {bool error = false}) => {
          'content': [
            {'type': 'text', 'text': t},
          ],
          'isError': error,
        };

    switch (method) {
      case 'initialize':
        reply({
          'protocolVersion': '2024-11-05',
          'capabilities': {'tools': {}},
          'serverInfo': {'name': 'SEG AI', 'version': AppConfig.appVersion},
        });
        return;
      case 'tools/list':
        reply({'tools': _activeTools});
        return;
      case 'tools/call':
        break;
      default:
        fail(-32601, 'Method not implemented: $method');
        return;
    }

    final name = (params['name'] ?? '').toString();
    final args = params['arguments'] is Map
        ? Map<String, dynamic>.from(params['arguments'] as Map)
        : <String, dynamic>{};
    if (name.startsWith('self.music.') && !music.configured) {
      reply(text('The music library is not set up on this device.',
          error: true));
      return;
    }
    switch (name) {
      case 'self.exam.start_timer':
        final n = args['seconds'] is num
            ? (args['seconds'] as num).toInt()
            : int.tryParse('${args['seconds'] ?? ''}') ?? 0;
        if (n <= 0) {
          reply(text('seconds must be a positive number', error: true));
          return;
        }
        _startCountdown(
            (args['label'] ?? 'Time').toString().trim(), n.clamp(5, 1800).toInt());
        reply(text('The countdown is on the screen.'));
        return;
      case 'self.exam.show_cue_card':
        final topic = (args['topic'] ?? '').toString().trim();
        final points = (args['points'] is List)
            ? (args['points'] as List)
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList()
            : <String>[];
        int secs(Object? v, int def, int lo, int hi) {
          final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
          return (n ?? def).clamp(lo, hi).toInt();
        }
        if (topic.isEmpty) {
          reply(text('Missing topic.', error: true));
          return;
        }
        _cueTimer?.cancel();
        cueCard = CueCard(
          topic: topic,
          points: points,
          prepSeconds: secs(args['prep_seconds'], 60, 10, 120),
          talkSeconds: secs(args['talk_seconds'], 120, 30, 180),
        );
        notifyListeners();
        // Công cụ được gọi sau khi AI đã nói xong (app đang nghe): bắt đầu
        // đếm giờ chuẩn bị ngay, không chờ lượt nói tiếp.
        if (state == CapyState.listening || state == CapyState.idle) {
          _listenTimer?.cancel();
          await _audio.stopMic();
          unawaited(_startCuePrep());
        }
        reply(text('The card is now on the screen. Read the topic and points '
            'aloud, then say the student has one minute to prepare. The app '
            'will count down, record the student talk and send it to you. Then '
            'ask one short rounding-off question.'));
        return;
      case 'self.exam.show_report':
        final scores = <ScoreItem>[];
        if (args['scores'] is List) {
          for (final e in args['scores'] as List) {
            if (e is Map) {
              final c = (e['criterion'] ?? '').toString().trim();
              final v = (e['score'] ?? '').toString().trim();
              if (c.isNotEmpty) scores.add(ScoreItem(c, v));
            }
          }
        }
        final tips = (args['tips'] is List)
            ? (args['tips'] as List)
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .take(5)
                .toList()
            : <String>[];
        report = ReportCard(
          student: (args['student'] ?? '').toString().trim(),
          exam: (args['exam'] ?? 'Speaking').toString().trim(),
          scores: scores,
          overall: (args['overall'] ?? '-').toString().trim(),
          tips: tips,
        );
        _reportTimer?.cancel();
        _reportTimer = Timer(const Duration(minutes: 5), closeReport);
        _flash(CapyFace.anMung, const Duration(milliseconds: 1800));
        notifyListeners();
        reply(text('The report and QR code are on the screen. Now say a short, '
            'warm summary in two or three sentences.'));
        return;
      case 'self.music.play':
        await music.ensureScanned();
        if (music.tracks.isEmpty) {
          reply(text('The music library is empty or cannot be reached: '
              '${music.status}'));
          return;
        }
        final q = (args['query'] ?? '').toString();
        final t = music.find(q);
        if (t == null) {
          reply(text('No song matching "$q". Some available songs: '
              '${music.sample(25).join('; ')}. Ask the user to choose one.'));
          return;
        }
        _queueTrack(t);
        reply(text('Found "${t.title}". It will start playing as soon as you '
            'finish speaking. Say one short sentence only.'));
        return;
      case 'self.music.list':
        await music.ensureScanned();
        reply(text(music.tracks.isEmpty
            ? 'No songs available: ${music.status}'
            : 'Songs (${music.tracks.length} total): '
                '${music.sample(40).join('; ')}'));
        return;
      case 'self.music.stop':
        _pendingTrack = null;
        await music.stop();
        reply(text('Music stopped.'));
        return;
      default:
        fail(-32602, 'Unknown tool: $name');
    }
  }

  // ---------------- Thẻ đề: chuẩn bị → nói → gửi bài ----------------

  // Bài nói dài được chép thành chữ ngay trên máy (LocalAsr), không gửi tiếng
  // lên server: server xiaozhi.me hay cắt/ngắt khi một lượt nghe dài 1–2 phút,
  // làm mất cả phiên thi. Hết giờ, app gửi cả bài (kèm thẻ đề) cho AI một lần.
  final LocalAsr _asr = LocalAsr();
  bool _cueRecording = false;

  /// Chữ đang nghe được trong phần nói của thẻ đề (hiện trên màn hình).
  String get cueTranscript => _asr.text;

  Future<void> _startCuePrep() async {
    final c = cueCard;
    if (c == null) return;
    c.phase = CuePhase.prep;
    c.endsAt = DateTime.now().add(Duration(seconds: c.prepSeconds));
    childText = '';
    capyText = '';
    _set(CapyState.thinking, CapyFace.suyNghi);
    _cueTimer?.cancel();
    _cueTimer = Timer(Duration(seconds: c.prepSeconds), startCueTalk);
    _listenTimer?.cancel();
    await _audio.stopMic();
    unawaited(_asr.load());
  }

  /// Học viên bấm "Bắt đầu chuẩn bị" (nếu AI đọc đề lâu hoặc bị kẹt).
  Future<void> startCuePrepNow() async {
    final c = cueCard;
    if (c == null || c.phase != CuePhase.reading) return;
    _ttsGeneration++;
    await _audio.stopPlayback();
    _listenTimer?.cancel();
    await _audio.stopMic();
    await _startCuePrep();
  }

  /// Hết giờ chuẩn bị, hoặc học viên bấm "Bắt đầu nói".
  Future<void> startCueTalk() async {
    final c = cueCard;
    if (c == null || c.phase == CuePhase.talk) return;
    _cueTimer?.cancel();
    c.phase = CuePhase.talk;
    c.endsAt = DateTime.now().add(Duration(seconds: c.talkSeconds));
    c.talkStartedAt = DateTime.now();
    childText = '';
    capyText = '';
    await _asr.load();
    _asr.start();
    _cueRecording = true;
    _listenTimer?.cancel();
    await _audio.startMic(); // tiếng chỉ vào LocalAsr (sendToServer = false)
    _audio.sendToServer = false;
    _set(CapyState.listening, CapyFace.binhThuong);
    _cueTimer = Timer(Duration(seconds: c.talkSeconds), finishCueTalk);
  }

  /// Hết giờ nói, hoặc học viên bấm "Xong": gửi cả bài cho AI.
  Future<void> finishCueTalk() async {
    final c = cueCard;
    if (c == null) return;
    _cueTimer?.cancel();
    if (!_cueRecording) {
      cueCard = null;
      notifyListeners();
      return;
    }
    _cueRecording = false;
    await _audio.stopMic();
    final transcript = _asr.finish();
    cueCard = null;
    final secs = c.talkStartedAt == null
        ? 0
        : DateTime.now().difference(c.talkStartedAt!).inSeconds;
    final dur = '${secs ~/ 60} min ${secs % 60} s';
    final points = c.points.isEmpty ? '' : ' (${c.points.join('; ')})';
    final msg = transcript.isEmpty
        ? '[Long turn finished. Task card: "${c.topic}"$points. The student '
            'spoke for $dur but nothing clear was recorded. Continue the test as '
            'the examiner.]'
        : '[Long turn finished. Task card: "${c.topic}"$points. The student spoke '
            'for $dur. Automatic transcript (no punctuation, may contain '
            'recognition errors): "$transcript". Continue the test as the '
            'examiner: briefly react, ask one rounding-off question, then go on '
            'with the next part.]';
    childText = transcript.isEmpty ? '(không nghe rõ)' : transcript;
    _addMsg(true, childText);
    _set(CapyState.thinking, CapyFace.suyNghi);
    // Kết nối có thể đã bị server ngắt trong 3 phút qua: nối lại nếu cần.
    if (_ws == null && !await _connect()) {
      errorText = 'Mất kết nối, không gửi được bài nói';
      await endConversation();
      return;
    }
    _replyOpen = false;
    _sendJson({
      'session_id': _sessionId,
      'type': 'listen',
      'state': 'detect',
      'text': msg,
    });
  }

  /// Bỏ thẻ đề (bấm Huỷ).
  Future<void> cancelCue() async {
    if (_cueRecording) {
      await finishCueTalk();
      return;
    }
    _cueTimer?.cancel();
    final wasPrep = cueCard?.phase == CuePhase.prep;
    cueCard = null;
    notifyListeners();
    if (wasPrep && _ws != null) await _startListening();
  }

  void closeReport() {
    _reportTimer?.cancel();
    report = null;
    notifyListeners();
  }

  /// Chờ AI nói xong câu ngắn rồi mới mở nhạc.
  void _queueTrack(Track t) {
    _pendingTrack = t;
    _pendingTimer?.cancel();
    // Phòng khi AI không nói gì sau khi gọi công cụ.
    _pendingTimer = Timer(const Duration(seconds: 6), () {
      if (_pendingTrack != null &&
          state != CapyState.speaking &&
          state != CapyState.thinking) {
        unawaited(_startPendingMusic());
      }
    });
  }

  Future<void> _startPendingMusic() async {
    final t = _pendingTrack;
    if (t == null) return;
    _pendingTrack = null;
    _pendingTimer?.cancel();
    await endConversation(); // đóng kết nối, về màn hình chờ
    try {
      await music.play(t);
      face = CapyFace.vui;
      sleeping = false;
      _sleepTimer?.cancel();
      _armWakeMic(); // vẫn gọi "Hi Nana" được để tắt nhạc
    } catch (e) {
      errorText = 'Không mở được bài "${t.title}"';
    }
    notifyListeners();
  }

  /// Tắt nhạc (bấm nút, chạm nhân vật).
  Future<void> stopMusic() async {
    _pendingTrack = null;
    await music.stop();
  }

  void _onTts(Map<String, dynamic> data) {
    switch (data['state']) {
      case 'start':
        _replyOpen = false;
        _listenTimer?.cancel();
        _audio.stopMic();
        capyText = '';
        _set(CapyState.speaking, CapyFace.noiMo);
        break;
      case 'sentence_start':
        final text = (data['text'] ?? '').toString().trim();
        if (text.isEmpty) break;
        capyText = text;
        if (_replyOpen && history.isNotEmpty && !history.last.fromChild) {
          history.last.text = '${history.last.text} $text';
        } else {
          _addMsg(false, text);
          _replyOpen = true;
        }
        if (state != CapyState.speaking) {
          state = CapyState.speaking;
          face = CapyFace.noiMo;
        }
        if (_isPraise(text)) {
          stars++;
          _flash(CapyFace.anMung, const Duration(milliseconds: 1600));
        } else if (text.endsWith('?') && speechAccent == null) {
          // Đang hỏi bé: lúc ngừng chờ thì tò mò.
          speechAccent = CapyFace.ngacNhien;
        }
        notifyListeners();
        break;
      case 'stop':
        _afterSpeech(_ttsGeneration);
        break;
    }
  }

  /// Capy nói xong thì tự nghe tiếp, như đang trò chuyện thật.
  Future<void> _afterSpeech(int generation) async {
    await _audio.waitPlaybackDone();
    if (generation != _ttsGeneration) return; // bé đã bấm ngắt
    if (state != CapyState.speaking) return;
    if (_pendingTrack != null) {
      await _startPendingMusic();
      return;
    }
    final cue = cueCard;
    if (cue != null) {
      if (cue.phase == CuePhase.reading) {
        unawaited(_startCuePrep());
      } else if (cue.phase == CuePhase.talk) {
        // AI lỡ nói chen trong lúc học viên nói: bật lại mic cho LocalAsr.
        await _audio.startMic();
        _audio.sendToServer = false;
        _set(CapyState.listening, CapyFace.binhThuong);
      } else {
        _set(CapyState.thinking, CapyFace.suyNghi);
      }
      return;
    }
    if (_ws == null) {
      await endConversation();
      return;
    }
    await _startListening();
  }

  void _onWsClosed() {
    final wasTalking = state == CapyState.listening ||
        state == CapyState.thinking ||
        state == CapyState.speaking ||
        state == CapyState.connecting;
    _ws = null;
    _wsSub?.cancel();
    _wsSub = null;
    if (_helloWait != null && !_helloWait!.isCompleted) {
      _helloWait!.completeError('closed');
    }
    if (_closingOnPurpose || _disposed) return;
    if (cueCard != null) {
      // Đang làm thẻ đề: giữ màn hình, đồng hồ, tiếp tục ghi. Kết nối lại khi
      // nộp bài (finishCueTalk).
      return;
    }
    if (wasTalking) {
      // Server tự đóng (hết lượt / tạm biệt): về màn hình chờ.
      endConversation();
    }
  }

  // ================= Biểu cảm =================

  static const _praiseWords = [
    'great job', 'good job', 'well done', 'excellent', 'perfect', 'amazing',
    'awesome', 'fantastic', 'that\'s right', 'very good',
    'giỏi quá', 'giỏi lắm', 'tuyệt vời', 'chính xác', 'đúng rồi', 'xuất sắc',
  ];

  bool _isPraise(String text) {
    final t = text.toLowerCase();
    return _praiseWords.any(t.contains);
  }

  /// Biểu cảm đặc biệt theo cảm xúc AI gửi về. null = cứ nhép miệng bình
  /// thường (hình nhép miệng vốn đã tươi cười, hợp với cảm xúc vui).
  CapyFace? _emotionFace(String emotion) {
    switch (emotion) {
      case 'sad':
      case 'crying':
        return CapyFace.buon;
      case 'embarrassed':
      case 'angry':
        return CapyFace.loLang;
      case 'laughing':
      case 'funny':
        return CapyFace.cuoiLon;
      case 'surprised':
      case 'shocked':
      case 'confused':
        return CapyFace.ngacNhien;
      case 'loving':
      case 'kissy':
        return CapyFace.vui;
    }
    return null;
  }

  /// Biểu cảm bùng nổ ngắn (vd. ăn mừng). Nhân vật tự quay lại nhép miệng
  /// khi hết thời gian, không cần đổi [face].
  void _flash(CapyFace f, [Duration d = const Duration(milliseconds: 1300)]) {
    burstFace = f;
    burstUntil = DateTime.now().add(d);
    burstId++;
    notifyListeners();
  }

  /// Âm lượng giọng Capy (đã bù độ trễ loa, nhân độ nhạy) – nhép miệng.
  double get voiceLevel =>
      _audio.levelAt(DateTime.now()
          .subtract(Duration(milliseconds: lipLatencyMs))) *
      lipSensitivity;

  /// Âm lượng micro lúc bé đang nói.
  double get micLevel => _audio.micLevel;

  Future<void> setLipSync({int? latencyMs, double? sensitivity}) async {
    if (latencyMs != null) lipLatencyMs = latencyMs;
    if (sensitivity != null) lipSensitivity = sensitivity;
    await AppPrefs.saveLipSync(lipLatencyMs, lipSensitivity);
    notifyListeners();
  }

  // ================= Tiện ích =================

  void _sendJson(Map<String, dynamic> m) {
    try {
      _ws?.sink.add(jsonEncode(m));
    } catch (_) {}
  }

  Future<void> _closeWs() async {
    _closingOnPurpose = true;
    final ws = _ws;
    _ws = null;
    await _wsSub?.cancel();
    _wsSub = null;
    if (ws != null) {
      try {
        await ws.sink.close();
      } catch (_) {}
    }
  }

  void _set(CapyState s, CapyFace f) {
    if (_disposed) return;
    state = s;
    face = f;
    sleeping = false;
    _sleepTimer?.cancel();
    _flashTimer?.cancel();
    if (s == CapyState.idle) _armSleep();
    if (s == CapyState.idle || s == CapyState.oops) _armWakeMic();
    notifyListeners();
  }

  void _armSleep() {
    _sleepTimer?.cancel();
    _sleepTimer = Timer(AppConfig.sleepAfter, () {
      if (state != CapyState.idle || _disposed) return;
      if (music.playing) return;
      sleeping = true;
      face = CapyFace.ngu;
      notifyListeners();
    });
  }

  /// Có người chạm vào màn hình chờ: Capy thức dậy, đếm lại giờ ngủ.
  void wake() {
    if (state != CapyState.idle) return;
    if (sleeping) {
      sleeping = false;
      face = CapyFace.chao;
      notifyListeners();
    }
    _armSleep();
  }

  // ================= Chạm vào nhân vật =================

  /// Bé chạm / vuốt / vuốt ve nhân vật ở màn hình chờ.
  void poke(PokeKind kind) {
    if (state != CapyState.idle && state != CapyState.oops) return;
    if (_capturing) return;
    final now = DateTime.now();
    if (now.difference(_lastPoke) < const Duration(milliseconds: 220)) return;
    _lastPoke = now;
    if (music.playing && kind != PokeKind.pet) {
      // Chạm vào nhân vật khi đang mở nhạc: tắt nhạc.
      unawaited(stopMusic());
      _react(kind, CapyFace.ngacNhien, 'Music off!', Sfx.boing(), 1000);
      return;
    }
    if (sleeping) {
      wake();
      _react(PokeKind.wakeUp, CapyFace.ngacNhien, 'Yawn… Hi there!',
          Sfx.yawn(), 1400);
      return;
    }
    _armSleep();
    switch (kind) {
      case PokeKind.head:
        _react(kind, CapyFace.ngacNhien, _pick(['Ouch!', 'Hey!', 'Oops!']),
            Sfx.ouch(), 1000);
        break;
      case PokeKind.belly:
        _react(kind, CapyFace.cuoiLon,
            _pick(['Hee hee! That tickles!', 'Haha, stop!', 'Tickle tickle!']),
            Sfx.giggle(), 1400);
        break;
      case PokeKind.feet:
        _react(kind, CapyFace.vui, _pick(['Boing!', 'Jump!', 'Wheee!']),
            Sfx.boing(), 1000);
        break;
      case PokeKind.pet:
        _react(kind, CapyFace.vui, _pick(['I love you!', 'So nice!', 'Mmm…']),
            Sfx.sparkle(), 1800);
        break;
      case PokeKind.swipeLeft:
      case PokeKind.swipeRight:
        _react(kind, CapyFace.ngacNhien, _pick(['Whoa!', 'Wow, dizzy!']),
            Sfx.whoosh(), 1100);
        break;
      case PokeKind.combo:
        _react(kind, CapyFace.anMung, _pick(['Yay!', 'Hooray!', 'Again!']),
            Sfx.yay(), 1500);
        break;
      case PokeKind.wakeUp:
        break;
    }
  }

  static final _rng = math.Random();
  String _pick(List<String> xs) => xs[_rng.nextInt(xs.length)];

  void _react(PokeKind kind, CapyFace f, String text, Int16List sound, int ms) {
    reactionKind = kind;
    reactionText = text;
    reactionId++;
    _flash(f, Duration(milliseconds: ms));
    unawaited(() async {
      await _audio.stopPlayback();
      await _audio.playPcm(sound);
    }());
  }

  // ================= Nhại giọng =================

  void _parrotFeed(Int16List pcm) {
    if (state != CapyState.idle && state != CapyState.listening) return;
    if (_audio.isPlaying) return; // không tự nghe lại tiếng của mình
    final lvl = _audio.micLevel;
    final th = math.max(AppConfig.parrotMinLevel, _noise * 3);
    if (!_capturing) {
      _pre.add(pcm);
      if (_pre.length > 6) _pre.removeAt(0);
      if (lvl > th) {
        _loud++;
      } else {
        _loud = 0;
        _noise = _noise * 0.95 + lvl * 0.05;
      }
      if (_loud >= 2) {
        _capturing = true;
        _quiet = 0;
        _rec
          ..clear()
          ..addAll(_pre);
        if (sleeping) wake();
        _set(CapyState.listening, CapyFace.binhThuong);
      }
      return;
    }
    _rec.add(pcm);
    if (lvl < th * 0.7) {
      _quiet++;
    } else {
      _quiet = 0;
    }
    if (_quiet >= 12 || _rec.length >= 134) {
      unawaited(_parrotPlay());
    }
  }

  Future<void> _parrotPlay() async {
    _capturing = false;
    _loud = 0;
    final int keep = math.max<int>(0, _rec.length - math.max<int>(0, _quiet - 3));
    final frames = _rec.sublist(0, keep);
    _rec.clear();
    _pre.clear();
    final total = frames.fold<int>(0, (a, f) => a + f.length);
    if (frames.length < 6) {
      _set(CapyState.idle, CapyFace.chao);
      return;
    }
    final all = Int16List(total);
    var o = 0;
    for (final f in frames) {
      all.setAll(o, f);
      o += f.length;
    }
    speechAccent = null;
    burstFace = null;
    _set(CapyState.speaking, CapyFace.noiMo);
    await _audio.playPcm(Sfx.chipmunk(all, factor: AppConfig.parrotPitch));
    await _audio.waitPlaybackDone();
    await Future.delayed(const Duration(milliseconds: 300));
    if (parrot && state == CapyState.speaking) {
      _set(CapyState.idle, CapyFace.vui);
    }
  }

  /// Capy đang mở miệng (giọng đang phát đủ to) – dùng để nhép miệng.
  bool get mouthOpen => _audio.currentLevel > AppConfig.mouthOpenLevel;

  @override
  void dispose() {
    _disposed = true;
    _listenTimer?.cancel();
    _oopsTimer?.cancel();
    _sleepTimer?.cancel();
    _flashTimer?.cancel();
    _pendingTimer?.cancel();
    _cueTimer?.cancel();
    _reportTimer?.cancel();
    _countdownTimer?.cancel();
    _asr.dispose();
    _micSub?.cancel();
    music.dispose();
    _closeWs();
    _audio.dispose();
    _wake.dispose();
    super.dispose();
  }
}
