import 'dart:ffi';
import 'dart:io' show Platform, exit;

import 'package:ffi/ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:win32/win32.dart';

/// Một màn hình gắn vào máy tính.
class KioskDisplay {
  final int index;
  final int left, top, width, height;
  final bool primary;
  KioskDisplay(
      this.index, this.left, this.top, this.width, this.height, this.primary);

  String get label =>
      'Màn hình ${index + 1}${primary ? ' (chính)' : ''} · $width×$height';
}

final List<KioskDisplay> _found = [];

int _enumProc(int hMonitor, int hdc, Pointer lpRect, int lParam) {
  final info = calloc<MONITORINFO>()..ref.cbSize = sizeOf<MONITORINFO>();
  try {
    if (GetMonitorInfo(hMonitor, info) != 0) {
      final r = info.ref.rcMonitor;
      _found.add(KioskDisplay(
        _found.length,
        r.left,
        r.top,
        r.right - r.left,
        r.bottom - r.top,
        (info.ref.dwFlags & MONITORINFOF_PRIMARY) != 0,
      ));
    }
  } finally {
    calloc.free(info);
  }
  return 1; // tiếp tục liệt kê
}

/// Chế độ quầy lễ tân trên Windows (máy 2 màn hình):
/// - Mở app toàn màn hình, không viền, trên màn hình cảm ứng đã chọn.
/// - "Không giành bàn phím": học sinh chạm vào app không làm mất con trỏ
///   gõ chữ của nhân viên ở màn hình kia.
/// Trên Android/iOS lớp này không làm gì.
class WindowsKiosk {
  static const _kEnabled = 'kiosk_enabled';
  static const _kDisplay = 'kiosk_display';
  static const _kNoActivate = 'kiosk_no_activate';

  static bool get supported => Platform.isWindows;

  static bool enabled = true;
  static int displayIndex = -1; // -1 = tự chọn
  static bool noActivate = true;

  static int _hwnd = 0;

  static List<KioskDisplay> displays() {
    if (!supported) return const [];
    _found.clear();
    final cb = Pointer.fromFunction<MONITORENUMPROC>(_enumProc, 0);
    EnumDisplayMonitors(0, nullptr, cb, 0);
    return List.of(_found);
  }

  static Future<void> load() async {
    if (!supported) return;
    final p = await SharedPreferences.getInstance();
    enabled = p.getBool(_kEnabled) ?? true;
    displayIndex = p.getInt(_kDisplay) ?? -1;
    noActivate = p.getBool(_kNoActivate) ?? true;
  }

  static Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kEnabled, enabled);
    await p.setInt(_kDisplay, displayIndex);
    await p.setBool(_kNoActivate, noActivate);
  }

  static int _findWindow() {
    if (_hwnd != 0) return _hwnd;
    final cls = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16();
    try {
      _hwnd = FindWindow(cls, nullptr);
    } finally {
      calloc.free(cls);
    }
    return _hwnd;
  }

  /// Màn hình sẽ dùng: đã chọn, hoặc màn hình phụ đầu tiên nếu có 2 màn.
  static KioskDisplay? target() {
    final ds = displays();
    if (ds.isEmpty) return null;
    if (displayIndex >= 0 && displayIndex < ds.length) return ds[displayIndex];
    return ds.firstWhere((d) => !d.primary, orElse: () => ds.first);
  }

  /// Áp dụng cài đặt cho cửa sổ app. Gọi sau khi app đã hiện lên.
  static Future<void> apply() async {
    if (!supported) return;
    var hwnd = 0;
    for (var i = 0; i < 20 && hwnd == 0; i++) {
      hwnd = _findWindow();
      if (hwnd == 0) await Future.delayed(const Duration(milliseconds: 100));
    }
    if (hwnd == 0) return;

    final multi = displays().length > 1;
    var ex = GetWindowLongPtr(hwnd, GWL_EXSTYLE);
    if (noActivate && multi) {
      ex |= WS_EX_NOACTIVATE | WS_EX_APPWINDOW;
    } else {
      ex &= ~WS_EX_NOACTIVATE;
    }
    SetWindowLongPtr(hwnd, GWL_EXSTYLE, ex);

    if (enabled) {
      final d = target();
      if (d == null) return;
      ShowWindow(hwnd, SW_RESTORE);
      SetWindowLongPtr(hwnd, GWL_STYLE, WS_POPUP | WS_VISIBLE);
      SetWindowPos(hwnd, HWND_TOP, d.left, d.top, d.width, d.height,
          SWP_FRAMECHANGED | SWP_SHOWWINDOW);
    } else {
      SetWindowLongPtr(hwnd, GWL_STYLE, WS_OVERLAPPEDWINDOW | WS_VISIBLE);
      SetWindowPos(
          hwnd, HWND_TOP, 0, 0, 0, 0, SWP_FRAMECHANGED | 0x0001 | 0x0002);
      ShowWindow(hwnd, SW_MAXIMIZE);
    }
  }

  /// Cho phép tạm thời gõ bàn phím vào app (khi nhân viên mở Cài đặt).
  static void allowKeyboard(bool allow) {
    if (!supported) return;
    final hwnd = _findWindow();
    if (hwnd == 0) return;
    var ex = GetWindowLongPtr(hwnd, GWL_EXSTYLE);
    if (allow) {
      ex &= ~WS_EX_NOACTIVATE;
      SetWindowLongPtr(hwnd, GWL_EXSTYLE, ex);
      SetForegroundWindow(hwnd);
    } else if (noActivate && displays().length > 1) {
      SetWindowLongPtr(hwnd, GWL_EXSTYLE, ex | WS_EX_NOACTIVATE);
    }
  }

  static void quit() => exit(0);
}
