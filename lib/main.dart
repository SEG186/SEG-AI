import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opus_dart/opus_dart.dart';
import 'package:opus_flutter/opus_flutter.dart' as opus_flutter;

import 'services/capy_session.dart';
import 'services/windows_kiosk.dart';
import 'ui/capy_colors.dart';
import 'ui/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Thư viện mã hoá giọng nói Opus.
  initOpus(await opus_flutter.load());

  // Chế độ kiosk: ẩn thanh trạng thái và thanh điều hướng.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  await WindowsKiosk.load();
  runApp(const CapyApp());

  // Windows: đợi cửa sổ hiện lên rồi đưa app sang màn hình cảm ứng.
  if (WindowsKiosk.supported) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 800), WindowsKiosk.apply);
    });
  }
}

class CapyApp extends StatefulWidget {
  const CapyApp({super.key});

  @override
  State<CapyApp> createState() => _CapyAppState();
}

class _CapyAppState extends State<CapyApp> {
  final CapySession _session = CapySession();

  @override
  void initState() {
    super.initState();
    _session.start();
  }

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SEG AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Baloo2',
        colorScheme: ColorScheme.fromSeed(
          seedColor: CapyColors.green,
          surface: CapyColors.background,
        ),
        useMaterial3: true,
      ),
      home: HomeScreen(session: _session),
    );
  }
}
