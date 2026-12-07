import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../config/app_theme.dart';
import '../config/backend_config.dart';
import '../utils/net_check.dart';

/// 网络自检页。真机上「连不上服务器」过去只能靠猜，这里把三个关键事实
/// 直接摊开：服务器地址、手机自己的 IP、以及一次真实探测的结果。
class NetworkCheckScreen extends StatefulWidget {
  const NetworkCheckScreen({super.key});

  @override
  State<NetworkCheckScreen> createState() => _NetworkCheckScreenState();
}

class _NetworkCheckScreenState extends State<NetworkCheckScreen> {
  late final TextEditingController _url =
      TextEditingController(text: BackendConfig.effectiveBaseUrl);

  List<String> _localIps = <String>[];
  bool _busy = true;
  String? _probeDetail;
  bool? _reachable;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _busy = true;
      _probeDetail = null;
      _reachable = null;
    });
    final List<String> ips = await _collectIps();
    final Stopwatch sw = Stopwatch()..start();
    String detail;
    bool ok = false;
    try {
      final http.Response res = await http
          .get(BackendConfig.uri('/api/health'))
          .timeout(const Duration(seconds: 5));
      sw.stop();
      ok = res.statusCode == 200 && res.body.contains('"ok":true');
      detail = 'HTTP ${res.statusCode} · ${sw.elapsedMilliseconds}ms\n'
          '${res.body.length > 160 ? '${res.body.substring(0, 160)}…' : res.body}';
    } catch (e) {
      sw.stop();
      detail = '${sw.elapsedMilliseconds}ms 后失败\n${_humanize(e)}';
    }
    if (!mounted) return;
    setState(() {
      _localIps = ips;
      _busy = false;
      _reachable = ok;
      _probeDetail = detail;
    });
  }

  Future<List<String>> _collectIps() async {
    final List<String> out = <String>[];
    try {
      final List<NetworkInterface> ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final NetworkInterface i in ifaces) {
        for (final InternetAddress a in i.addresses) {
          out.add(a.address);
        }
      }
    } catch (_) {
      // 拿不到就留空，界面会提示「未获取到」
    }
    return out;
  }

  String _humanize(Object e) {
    final String s = e.toString();
    if (s.contains('TimeoutException')) return '连接超时（对方没有任何回应）';
    if (s.toLowerCase().contains('refused')) return '连接被拒绝（端口没在监听）';
    if (s.toLowerCase().contains('permitted') ||
        s.toLowerCase().contains('permission')) {
      return '被系统拦截（本地网络权限）';
    }
    return s.length > 150 ? '${s.substring(0, 150)}…' : s;
  }

  @override
  Widget build(BuildContext context) {
    final String host = NetCheck.hostOf(BackendConfig.effectiveBaseUrl) ?? '';
    final List<String> localIpOnly = _localIps.toList();
    final bool sameSubnet =
        host.isEmpty ? false : NetCheck.anyInServerSubnet(localIpOnly, host);
    final String? advice = NetCheck.diagnose(
      serverUrl: BackendConfig.effectiveBaseUrl,
      localIps: localIpOnly,
      reachable: _reachable,
    );

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        elevation: 0,
        title: const Text('网络自检',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        actions: <Widget>[
          IconButton(
            onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: '重新检测',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: <Widget>[
          _card(
            title: '服务器地址',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  controller: _url,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'http://192.168.x.x:8080',
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.line),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saveUrl,
                        child: const Text('保存并重测'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: _resetUrl,
                      child: const Text('恢复默认'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '编译时注入：${BackendConfig.compileTimeBaseUrl}'
                  '${BackendConfig.overrideBaseUrl == null ? '' : '\n当前使用手动保存的地址'}',
                  style: const TextStyle(fontSize: 10.5, color: AppColors.faint),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _card(
            title: '手机自己的地址',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (_localIps.isEmpty)
                  const Text('未获取到（可能没连 Wi-Fi，或只有蜂窝网络）',
                      style: TextStyle(fontSize: 12, color: AppColors.sub))
                else
                  ..._localIps.map((String ip) => Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(ip,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                      )),
                const SizedBox(height: 6),
                _flag(
                  sameSubnet,
                  sameSubnet ? '与服务器在同一 /24 网段' : '与服务器不在同一网段',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _card(
            title: '探测 /api/health',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (_busy)
                  const Row(
                    children: <Widget>[
                      SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                      SizedBox(width: 8),
                      Text('检测中…', style: TextStyle(fontSize: 12)),
                    ],
                  )
                else ...<Widget>[
                  _flag(_reachable == true,
                      _reachable == true ? '服务器可达' : '服务器不可达'),
                  const SizedBox(height: 8),
                  Text(_probeDetail ?? '',
                      style: const TextStyle(
                          fontSize: 11, height: 1.6, color: AppColors.sub)),
                ],
              ],
            ),
          ),
          if (advice != null) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: AppColors.orangeLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.warning_amber_rounded,
                      size: 16, color: AppColors.orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(advice,
                        style: const TextStyle(
                            fontSize: 12, height: 1.65, color: AppColors.ink)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _card({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.sub)),
          const SizedBox(height: 9),
          child,
        ],
      ),
    );
  }

  Widget _flag(bool ok, String text) {
    return Row(
      children: <Widget>[
        Icon(ok ? Icons.check_circle : Icons.cancel,
            size: 14, color: ok ? AppColors.green2 : AppColors.red),
        const SizedBox(width: 5),
        Flexible(
          child: Text(text,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: ok ? AppColors.green : AppColors.red)),
        ),
      ],
    );
  }

  Future<void> _saveUrl() async {
    final String raw = _url.text.trim();
    if (raw.isEmpty) {
      await _resetUrl();
      return;
    }
    await BackendConfig.setOverride(raw);
    _url.text = BackendConfig.effectiveBaseUrl;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('已保存，正在重新检测'),
      behavior: SnackBarBehavior.floating,
    ));
    await _refresh();
  }

  Future<void> _resetUrl() async {
    await BackendConfig.setOverride(null);
    _url.text = BackendConfig.effectiveBaseUrl;
    if (!mounted) return;
    await _refresh();
  }
}
