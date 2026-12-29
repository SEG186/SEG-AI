import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// SEG Admin: mở console xiaozhi.me (đăng nhập một lần), quét mã QR trên màn
/// hình kích hoạt của SEG AI, rồi tự gắn máy vào đúng agent có sẵn (设备 → 绑定新设备).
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
        final msg = m.message;
        final agent = _last?.agent ?? '';
        setState(() => _status = switch (msg) {
              'bound' => '✅ Đã gắn máy vào $agent. Máy SEG AI sẽ tự vào trong vài giây.',
              'filled' => 'Đã điền mã vào $agent. Bấm 绑定 (Bind) để xác nhận.',
              'noagent' =>
                'Không thấy agent "$agent" trên console. Kiểm tra tên agent, hoặc gắn tay (mã đã copy).',
              'noagentname' =>
                'Mã QR không có tên agent: mở 设备 của agent cần gắn → 绑定新设备 → dán mã.',
              'nobind' || 'noinput' =>
                'Không tìm thấy ô nhập mã. Mã đã copy sẵn: giữ vào ô và chọn Dán.',
              _ when msg.startsWith('error:') =>
                'Chưa gắn được: ${msg.substring(6)}',
              _ => msg,
            });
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
      _status = r.agent.isEmpty ? 'Đang mở…' : 'Đang gắn vào ${r.agent}…';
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

  /// Thêm máy vào agent CÓ SẴN (không dùng nút "Add Device" vì nút đó tạo
  /// agent mới): tìm thẻ agent theo tên → 设备/Devices → 绑定新设备 → điền mã → 绑定.
  Future<void> _fill(String code) async {
    final agent = _last?.agent ?? '';
    final js = """
(async function(code, agent){
  var sleep=function(ms){return new Promise(function(r){setTimeout(r,ms);});};
  var vis=function(e){return !!(e.offsetWidth||e.offsetHeight||e.getClientRects().length);};
  var txt=function(e){return (e.innerText||'').trim();};
  var norm=function(s){return (s||'').replace(/\\s+/g,'').toLowerCase();};
  var report=function(m){ if(window.SegAdmin) SegAdmin.postMessage(m); };
  async function waitFor(fn, ms){
    var t=Date.now();
    while(Date.now()-t<(ms||8000)){ var v=fn(); if(v) return v; await sleep(150); }
    return null;
  }
  function dialogs(){ return [].slice.call(document.querySelectorAll('[role=dialog]')).filter(vis); }
  function dlgButtons(){
    var ds=dialogs(); if(!ds.length) return [];
    return [].slice.call(ds[ds.length-1].querySelectorAll('button')).filter(vis);
  }
  // Đóng hộp thoại đang mở (nếu có).
  for(var k=0;k<3 && dialogs().length;k++){
    var c=dlgButtons().filter(function(b){return /^(关闭|close|返回|back)\$/i.test(txt(b));})[0];
    if(!c) break; c.click(); await sleep(400);
  }
  if(!agent){ report('noagentname'); return; }
  // 1. Tìm thẻ agent theo tên và bấm "设备 (n)" / "Devices (n)".
  var devBtn=await waitFor(function(){
    var bs=[].slice.call(document.querySelectorAll('button')).filter(function(b){
      return vis(b)&&/^(设备|devices?)\\s*\\(\\d+\\)\$/i.test(txt(b));
    });
    for(var i=0;i<bs.length;i++){
      var c=bs[i];
      while(c && c.querySelectorAll('button').length<4) c=c.parentElement;
      if(c && c.innerText.split('\\n').some(function(l){return norm(l)===norm(agent);})) return bs[i];
    }
    return null;
  }, 10000);
  if(!devBtn){ report('noagent'); return; }
  devBtn.click();
  // 2. Bấm "绑定新设备" / "Bind new device".
  var bindNew=await waitFor(function(){
    return dlgButtons().filter(function(b){return /绑定新设备|新设备|new device/i.test(txt(b));})[0];
  });
  if(!bindNew){ report('nobind'); return; }
  bindNew.click();
  // 3. Điền mã 6 số.
  var input=await waitFor(function(){
    var ds=dialogs(); if(!ds.length) return null;
    var d=ds[ds.length-1];
    return d.querySelector('input[maxlength="6"]')||d.querySelector('input');
  });
  if(!input){ report('noinput'); return; }
  var setter=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set;
  input.focus(); setter.call(input, code);
  input.dispatchEvent(new Event('input',{bubbles:true}));
  input.dispatchEvent(new Event('change',{bubbles:true}));
  await sleep(500);
  // 4. Bấm "绑定" / "Bind".
  var ok=dlgButtons().filter(function(b){return /^(绑定|bind)\$/i.test(txt(b));})[0];
  if(!ok||ok.disabled){ report('filled'); return; }
  ok.click();
  await sleep(1800);
  var ds=dialogs();
  var last=ds.length?ds[ds.length-1]:null;
  if(last && /绑定设备到|bind device to/i.test(last.innerText)){
    var lines=last.innerText.split('\\n').filter(function(l){return l.trim();});
    report('error:'+lines.slice(0,6).join(' | ').slice(0,160));
  } else {
    report('bound');
  }
})(${jsonEncode(code)}, ${jsonEncode(agent)});
""";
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
