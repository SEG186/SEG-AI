import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// SEG Admin: mở console xiaozhi.me (đăng nhập một lần), quét mã QR trên màn
/// hình kích hoạt của SEG AI, rồi tự bấm "Add Device" và điền mã 6 số.
void main() => runApp(const SegAdminApp());

const _consoleUrl = 'https://xiaozhi.me/console/agents';
const _green = Color(0xFF2E7D4F);

class SegAdminApp extends StatelessWidget {
  const SegAdminApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'SEG Admin',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: _green, useMaterial3: true),
        home: const ConsolePage(),
      );
}

/// Mã đọc được từ QR: mã kích hoạt và tên agent nên gắn.
class ScanResult {
  final String code;
  final String agent;
  const ScanResult(this.code, this.agent);

  /// QR của SEG AI là đường dẫn
  /// https://xiaozhi.me/console/agents?seg_code=123456&seg_agent=...
  /// Cũng nhận QR chỉ chứa 6 chữ số.
  static ScanResult? parse(String raw) {
    final t = raw.trim();
    final digits = RegExp(r'^\d{6}$');
    if (digits.hasMatch(t)) return ScanResult(t, '');
    final uri = Uri.tryParse(t);
    final code = uri?.queryParameters['seg_code'] ?? '';
    if (digits.hasMatch(code)) {
      return ScanResult(code, uri?.queryParameters['seg_agent'] ?? '');
    }
    final m = RegExp(r'(?<!\d)(\d{6})(?!\d)').firstMatch(t);
    return m == null ? null : ScanResult(m.group(1)!, '');
  }
}

class ConsolePage extends StatefulWidget {
  const ConsolePage({super.key});

  @override
  State<ConsolePage> createState() => _ConsolePageState();
}

class _ConsolePageState extends State<ConsolePage> {
  late final WebViewController _web;
  int _progress = 0;
  ScanResult? _last;
  String _status = '';

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) => setState(() => _progress = p),
      ))
      // Kênh nhận kết quả điền mã từ trang web (phải thêm trước khi tải trang).
      ..addJavaScriptChannel('SegAdmin', onMessageReceived: (m) {
        if (!mounted) return;
        setState(() => _status = m.message == 'ok'
            ? 'Đã điền mã. Chọn agent rồi bấm xác nhận.'
            : 'Không thấy ô nhập mã. Mã đã copy sẵn: giữ vào ô và chọn Dán.');
      })
      ..loadRequest(Uri.parse(_consoleUrl));
  }

  // ---------------- Quét QR ----------------

  Future<void> _scan() async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const ScanPage()),
    );
    if (raw == null) return;
    final r = ScanResult.parse(raw);
    if (r == null) {
      _toast('Mã QR không có mã kích hoạt 6 số');
      return;
    }
    await _useCode(r);
  }

  Future<void> _typeCode() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Nhập mã kích hoạt'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(hintText: '6 chữ số trên màn hình SEG AI'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Huỷ')),
          FilledButton(
              onPressed: () => Navigator.pop(d, ctrl.text.trim()),
              child: const Text('Điền mã')),
        ],
      ),
    );
    final r = code == null ? null : ScanResult.parse(code);
    if (r != null) await _useCode(r);
  }

  Future<void> _useCode(ScanResult r) async {
    setState(() {
      _last = r;
      _status = 'Đang mở Add Device…';
    });
    await Clipboard.setData(ClipboardData(text: r.code));
    // Về trang Agents nếu đang ở trang khác.
    final url = await _web.currentUrl() ?? '';
    if (!url.contains('/console/agents')) {
      await _web.loadRequest(Uri.parse(_consoleUrl));
      await Future.delayed(const Duration(seconds: 3));
    }
    await _fill(r.code);
  }

  /// Bấm nút "Add Device" (nếu hộp thoại chưa mở) rồi điền mã vào ô nhập.
  Future<void> _fill(String code) async {
    final js = '''
(function(code){
  function vis(e){return !!(e.offsetWidth||e.offsetHeight||e.getClientRects().length);}
  function dialog(){
    var ds=[].slice.call(document.querySelectorAll('[role=dialog],.el-dialog,.ant-modal,.modal,.n-modal,.arco-modal,[class*=dialog],[class*=Dialog],[class*=modal],[class*=Modal]')).filter(vis);
    return ds.length?ds[ds.length-1]:null;
  }
  function inputsIn(root){
    return [].slice.call((root||document).querySelectorAll('input')).filter(function(i){
      return vis(i)&&!i.disabled&&!i.readOnly&&['text','tel','number','search',''].indexOf(i.type)>=0;
    });
  }
  function setVal(el,v){
    var setter=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set;
    el.focus(); setter.call(el,v);
    el.dispatchEvent(new Event('input',{bubbles:true}));
    el.dispatchEvent(new Event('change',{bubbles:true}));
  }
  function fill(){
    var d=dialog();
    if(!d) return false;
    var ins=inputsIn(d);
    if(!ins.length) return false;
    var boxes=ins.filter(function(i){return i.maxLength==1;});
    if(boxes.length>=6){
      for(var k=0;k<6;k++) setVal(boxes[k],code[k]);
      return true;
    }
    var el=ins.filter(function(i){
      return /code|码|device|设备|验证|activation/i.test((i.placeholder||'')+' '+(i.name||'')+' '+(i.id||''));
    })[0]||ins.filter(function(i){return !i.value;})[0]||ins[0];
    setVal(el,code);
    return true;
  }
  if(!dialog()||!inputsIn(dialog()).length){
    var btn=[].slice.call(document.querySelectorAll('button,a,[role=button]')).filter(function(b){
      return vis(b)&&/add device|添加设备|thêm thiết bị/i.test(b.innerText||'');
    })[0];
    if(btn) btn.click();
  }
  var tries=0;
  (function loop(){
    if(fill()){ window.SegAdmin&&SegAdmin.postMessage('ok'); return; }
    if(++tries>25){ window.SegAdmin&&SegAdmin.postMessage('noinput'); return; }
    setTimeout(loop,200);
  })();
  return 'started';
})(${jsonEncode(code)});
''';
    try {
      await _web.runJavaScript(js);
    } catch (e) {
      setState(() => _status = 'Không điền tự động được. Mã đã copy sẵn.');
    }
  }

  void _toast(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  // ---------------- Giao diện ----------------

  @override
  Widget build(BuildContext context) {
    final last = _last;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _web.canGoBack()) {
          await _web.goBack();
        } else if (context.mounted) {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: _green,
          foregroundColor: Colors.white,
          title: const Text('SEG Admin'),
          actions: [
            IconButton(
              tooltip: 'Nhập mã bằng tay',
              icon: const Icon(Icons.dialpad_rounded),
              onPressed: _typeCode,
            ),
            IconButton(
              tooltip: 'Tải lại',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => _web.loadRequest(Uri.parse(_consoleUrl)),
            ),
          ],
          bottom: _progress < 100
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(3),
                  child: LinearProgressIndicator(value: _progress / 100),
                )
              : null,
        ),
        body: Column(children: [
          if (last != null)
            Material(
              color: const Color(0xFFDDF3E4),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Mã: ${last.code}',
                            style: const TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w800)),
                        if (last.agent.isNotEmpty)
                          Text('Gắn vào agent: ${last.agent}',
                              style: const TextStyle(fontSize: 14)),
                        if (_status.isNotEmpty)
                          Text(_status,
                              style: const TextStyle(
                                  fontSize: 13, color: Colors.black54)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Điền lại mã',
                    icon: const Icon(Icons.edit_note_rounded),
                    onPressed: () => _fill(last.code),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setState(() => _last = null),
                  ),
                ]),
              ),
            ),
          Expanded(child: WebViewWidget(controller: _web)),
        ]),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: _green,
          foregroundColor: Colors.white,
          onPressed: _scan,
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: const Text('Quét mã SEG AI'),
        ),
      ),
    );
  }
}

/// Màn hình quét mã QR bằng camera.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final _ctrl = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: const Text('Quét mã QR trên màn hình SEG AI'),
        ),
        body: Stack(children: [
          MobileScanner(
            controller: _ctrl,
            onDetect: (cap) {
              if (_done) return;
              for (final b in cap.barcodes) {
                final v = b.rawValue;
                if (v != null && v.isNotEmpty) {
                  _done = true;
                  Navigator.of(context).pop(v);
                  return;
                }
              }
            },
          ),
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
        ]),
      );
}
