/// Cấu hình chung của app Capy SEG.
class AppConfig {
  /// Địa chỉ OTA của server chính thức xiaozhi.me.
  /// Nếu sau này tự host xiaozhi-esp32-server trên NAS, đổi địa chỉ này
  /// trong màn hình Cài đặt ẩn (giữ ngón tay 3 giây lên logo).
  static const String defaultOtaUrl = 'https://api.tenclass.net/xiaozhi/ota/';

  static const String appName = 'capy-seg';
  /// Số phiên bản hiển thị: 1.001, 1.002… (CI tự tăng theo số lần cập nhật,
  /// truyền vào bằng --dart-define=APP_VERSION). Bản build tay hiện "dev".
  static const String appVersion =
      String.fromEnvironment('APP_VERSION', defaultValue: 'dev');
  static const String boardType = 'flutter-kiosk';

  /// Âm thanh gửi lên server: 16 kHz, mono, mỗi gói Opus 60 ms.
  static const int sampleRate = 16000;
  static const int channels = 1;
  static const int frameDurationMs = 60;
  static int get samplesPerFrame => sampleRate * frameDurationMs ~/ 1000;

  /// Bé không nói gì trong khoảng này thì Capy hiện "Chưa nghe rõ".
  static const Duration listenTimeout = Duration(seconds: 12);

  /// Nhại giọng: âm lượng tối thiểu coi là bé đang nói, và độ cao giọng
  /// khi nhại (1.5 = nhanh và cao hơn 1,5 lần, giống Talking Tom).
  static const double parrotMinLevel = 0.02;
  static const double parrotPitch = 1.5;

  /// Không ai dùng bao lâu thì Capy ngủ gật.
  static const Duration sleepAfter = Duration(minutes: 2);

  /// Bù độ trễ loa khi nhép miệng (ms): loa phát chậm hơn lúc app đưa
  /// âm thanh vào, nên miệng phải chờ một chút cho khớp tiếng.
  static const int lipLatencyMs = 160;

  /// Âm lượng giọng (0..1) vượt ngưỡng này thì Capy mở miệng.
  static const double mouthOpenLevel = 0.03;

  /// Màn hình "Chưa nghe rõ" hiện bao lâu rồi quay về màn hình chờ.
  static const Duration oopsDuration = Duration(seconds: 5);
}
