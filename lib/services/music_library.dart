import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart' as ap;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Một bài nhạc trong thư viện.
class Track {
  final String title; // tên file bỏ đuôi
  final String location; // đường dẫn file (Windows/UNC) hoặc URL WebDAV
  final String _key; // tên đã bỏ dấu, viết thường – để tìm

  Track(this.title, this.location) : _key = MusicLibrary.normalize(title);
}

/// Thư viện nhạc trên NAS.
///
/// Nguồn nhạc có 2 kiểu:
///  - Thư mục mạng / ổ đĩa: `\\192.168.1.50\music` hoặc `D:\Nhac`
///    (chỉ dùng được trên máy tính Windows).
///  - WebDAV của NAS: `http://192.168.1.50:5005/music`
///    (dùng được trên Android, iPad và cả Windows).
class MusicLibrary {
  static const _kSource = 'music_source';
  static const _kUser = 'music_user';
  static const _kPass = 'music_pass';
  static const _exts = {'.mp3', '.m4a', '.aac', '.wav', '.ogg', '.flac'};

  String source = '';
  String user = '';
  String pass = '';

  List<Track> tracks = [];
  String status = 'Chưa quét';
  DateTime? _scannedAt;

  final ap.AudioPlayer _player = ap.AudioPlayer();
  StreamSubscription? _doneSub;
  Track? nowPlaying;
  bool get playing => nowPlaying != null;

  /// Gọi khi bài hát kết thúc hoặc bị dừng.
  VoidCallback? onStopped;

  bool get configured => source.trim().isNotEmpty;
  bool get isWebDav => source.trim().toLowerCase().startsWith('http');

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    source = p.getString(_kSource) ?? '';
    user = p.getString(_kUser) ?? '';
    pass = p.getString(_kPass) ?? '';
    // Phát qua loa ngoài, không tắt micro (để vẫn gọi "Hi Nana" được).
    try {
      await _player.setAudioContext(ap.AudioContext(
        iOS: ap.AudioContextIOS(
          category: ap.AVAudioSessionCategory.playAndRecord,
          options: const {
            ap.AVAudioSessionOptions.defaultToSpeaker,
            ap.AVAudioSessionOptions.allowBluetooth,
          },
        ),
      ));
    } catch (e) {
      debugPrint('Nhạc: audio context lỗi: $e');
    }
    _doneSub = _player.onPlayerComplete.listen((_) => _finished());
  }

  Future<void> save(String src, String u, String pw) async {
    source = src.trim();
    user = u.trim();
    pass = pw;
    tracks = [];
    _scannedAt = null;
    status = 'Chưa quét';
    final p = await SharedPreferences.getInstance();
    await p.setString(_kSource, source);
    await p.setString(_kUser, user);
    await p.setString(_kPass, pass);
  }

  // ---------------- Quét thư viện ----------------

  /// Quét lại nếu chưa quét hoặc đã quá 10 phút.
  Future<void> ensureScanned() async {
    if (!configured) return;
    final t = _scannedAt;
    if (t != null &&
        tracks.isNotEmpty &&
        DateTime.now().difference(t) < const Duration(minutes: 10)) {
      return;
    }
    await scan();
  }

  Future<int> scan() async {
    if (!configured) {
      status = 'Chưa nhập đường dẫn thư mục nhạc';
      return 0;
    }
    try {
      final found = isWebDav ? await _scanWebDav() : await _scanFolder();
      found.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      tracks = found;
      _scannedAt = DateTime.now();
      status = 'Tìm thấy ${tracks.length} bài';
    } catch (e) {
      status = 'Lỗi đọc thư mục nhạc: $e';
      debugPrint(status);
    }
    return tracks.length;
  }

  Future<List<Track>> _scanFolder() async {
    final out = <Track>[];
    final dir = Directory(source.trim());
    await for (final e in dir.list(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final name = e.path.split(RegExp(r'[\\/]')).last;
      final dot = name.lastIndexOf('.');
      if (dot <= 0) continue;
      if (!_exts.contains(name.substring(dot).toLowerCase())) continue;
      out.add(Track(name.substring(0, dot), e.path));
      if (out.length >= 5000) break;
    }
    return out;
  }

  String get _auth =>
      'Basic ${base64Encode(utf8.encode('$user:$pass'))}';

  HttpClient _client() =>
      HttpClient()..connectionTimeout = const Duration(seconds: 8);

  Future<List<Track>> _scanWebDav() async {
    var base = source.trim();
    if (!base.endsWith('/')) base = '$base/';
    final root = Uri.parse(base);
    final out = <Track>[];
    final queue = <Uri>[root];
    final seen = <String>{};
    final client = _client();
    try {
      while (queue.isNotEmpty && seen.length < 300) {
        final dir = queue.removeAt(0);
        if (!seen.add(dir.path)) continue;
        final req = await client.openUrl('PROPFIND', dir);
        req.headers.set('Depth', '1');
        if (user.isNotEmpty) req.headers.set('Authorization', _auth);
        req.headers.contentType =
            ContentType('application', 'xml', charset: 'utf-8');
        req.write('<?xml version="1.0" encoding="utf-8"?>'
            '<propfind xmlns="DAV:"><prop><resourcetype/></prop></propfind>');
        final res = await req.close();
        final body = await res.transform(utf8.decoder).join();
        if (res.statusCode == 401) throw 'sai tên đăng nhập hoặc mật khẩu NAS';
        if (res.statusCode >= 400) throw 'NAS trả lỗi ${res.statusCode}';
        for (final m in _respRe.allMatches(body)) {
          final block = m.group(1)!;
          final href = _hrefRe.firstMatch(block)?.group(1)?.trim();
          if (href == null || href.isEmpty) continue;
          final url = dir.resolve(href.replaceAll('&amp;', '&'));
          if (url.path == dir.path) continue; // chính thư mục đang quét
          if (_collRe.hasMatch(block)) {
            queue.add(url.path.endsWith('/') ? url : url.replace(path: '${url.path}/'));
            continue;
          }
          final name = Uri.decodeComponent(url.pathSegments.lastWhere(
              (s) => s.isNotEmpty,
              orElse: () => ''));
          final dot = name.lastIndexOf('.');
          if (dot <= 0) continue;
          if (!_exts.contains(name.substring(dot).toLowerCase())) continue;
          out.add(Track(name.substring(0, dot), url.toString()));
          if (out.length >= 5000) return out;
        }
      }
    } finally {
      client.close(force: true);
    }
    return out;
  }

  static final _respRe = RegExp(r'<(?:\w+:)?response\b[^>]*>(.*?)</(?:\w+:)?response>',
      dotAll: true, caseSensitive: false);
  static final _hrefRe = RegExp(r'<(?:\w+:)?href\b[^>]*>(.*?)</(?:\w+:)?href>',
      dotAll: true, caseSensitive: false);
  static final _collRe =
      RegExp(r'<(?:\w+:)?collection\b', caseSensitive: false);

  // ---------------- Tìm bài ----------------

  /// Tìm bài khớp nhất với câu bé nói. Chuỗi rỗng → bài ngẫu nhiên.
  Track? find(String query) {
    if (tracks.isEmpty) return null;
    final q = normalize(query);
    if (q.isEmpty || q == 'random' || q == 'ngau nhien' || q == 'bat ky') {
      return tracks[DateTime.now().microsecond % tracks.length];
    }
    final words = q.split(' ').where((w) => w.length > 1 || q.length <= 2).toList();
    Track? best;
    var bestScore = 0.0;
    for (final t in tracks) {
      var score = 0.0;
      if (t._key == q) score += 100;
      if (t._key.contains(q)) score += 20;
      for (final w in words) {
        if (t._key.contains(w)) score += 3 + w.length / 4;
      }
      // Ưu tiên tên ngắn (khớp sát hơn) khi điểm bằng nhau.
      score -= t._key.length / 1000;
      if (score > bestScore) {
        bestScore = score;
        best = t;
      }
    }
    return bestScore >= 3 ? best : null;
  }

  /// Vài tên bài để AI gợi ý khi không tìm thấy.
  List<String> sample([int n = 30]) =>
      tracks.take(n).map((t) => t.title).toList();

  // ---------------- Phát nhạc ----------------

  Future<void> play(Track t) async {
    await stop(notify: false);
    nowPlaying = t;
    try {
      if (isWebDav) {
        final file = await _download(t);
        await _player.play(ap.DeviceFileSource(file.path));
      } else if (t.location.startsWith(r'\\')) {
        // Thư mục mạng (\\NAS\...): chép về máy rồi phát cho chắc.
        final file = await _copyLocal(t);
        await _player.play(ap.DeviceFileSource(file.path));
      } else {
        await _player.play(ap.DeviceFileSource(t.location));
      }
    } catch (e) {
      debugPrint('Nhạc: không phát được ${t.title}: $e');
      nowPlaying = null;
      onStopped?.call();
      rethrow;
    }
  }

  Future<File> _copyLocal(Track t) async {
    final file = await _cacheFile(t);
    if (await file.exists() && await file.length() > 0) return file;
    await File(t.location).copy('${file.path}.part');
    await File('${file.path}.part').rename(file.path);
    return file;
  }

  Future<File> _cacheFile(Track t) async {
    final dir = Directory('${Directory.systemTemp.path}/seg_ai_music');
    if (!await dir.exists()) await dir.create(recursive: true);
    final ext = t.location.substring(t.location.lastIndexOf('.'));
    final safe = t.title.replaceAll(RegExp(r'[^\w\- ]', unicode: true), '_');
    // Giữ thư mục tạm gọn: xoá bớt khi quá 40 bài.
    final old = await dir.list().where((e) => e is File).toList();
    if (old.length > 40) {
      for (final f in old.take(old.length - 40)) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
    final id = t.location.hashCode.toUnsigned(32).toRadixString(16);
    return File('${dir.path}/${safe}_$id$ext');
  }

  Future<File> _download(Track t) async {
    final file = await _cacheFile(t);
    if (await file.exists() && await file.length() > 0) return file;
    final client = _client();
    try {
      final req = await client.getUrl(Uri.parse(t.location));
      if (user.isNotEmpty) req.headers.set('Authorization', _auth);
      final res = await req.close();
      if (res.statusCode >= 400) throw 'NAS trả lỗi ${res.statusCode}';
      final tmp = File('${file.path}.part');
      final sink = tmp.openWrite();
      await res.pipe(sink);
      await tmp.rename(file.path);
      return file;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> stop({bool notify = true}) async {
    final was = nowPlaying != null;
    nowPlaying = null;
    try {
      await _player.stop();
    } catch (_) {}
    if (was && notify) onStopped?.call();
  }

  void _finished() {
    if (nowPlaying == null) return;
    nowPlaying = null;
    onStopped?.call();
  }

  Future<void> dispose() async {
    await _doneSub?.cancel();
    await _player.dispose();
  }

  // ---------------- Bỏ dấu tiếng Việt ----------------

  static const _from =
      'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
  static const _to =
      'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';

  static String normalize(String s) {
    final lower = s.toLowerCase();
    final b = StringBuffer();
    for (final r in lower.runes) {
      final ch = String.fromCharCode(r);
      final i = _from.indexOf(ch);
      b.write(i >= 0 ? _to[i] : ch);
    }
    return b
        .toString()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim()
        .replaceAll(RegExp(r' +'), ' ');
  }
}
