import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 随缘旅行后端 API 地址。
///
/// 数据库 / Redis 凭据只在服务端 .env 里，App 只知道 API 地址，不直连数据库。
/// 后端已部署在阿里云 121.40.180.53（systemd 托管，端口 8080）。
///
/// 常见取值：
///   线上（默认）       http://121.40.180.53:8080
///   本机开发           http://127.0.0.1:8080
///   Android 模拟器     http://10.0.2.2:8080
///   真机连本机后端     http://<Mac 的局域网 IP>:8080
/// 上线正式版务必加域名 + HTTPS，并把 Info.plist 的明文网络例外收紧。
class BackendConfig {
  BackendConfig._();

  static const String baseUrl = String.fromEnvironment(
    'SUIYUAN_API_BASE',
    defaultValue: 'http://121.40.180.53:8080',
  );

  static const String _kOverride = 'suiyuan_api_base_override';

  /// 运行时覆盖值（存本地）。编译进去的地址是「默认值」，
  /// 换 Wi-Fi 导致 Mac 的 IP 变了、或想临时指到另一台机器时不必重新编译。
  static String? _override;

  static String? get overrideBaseUrl => _override;

  /// 编译期注入的地址（仅把 Android 的 127.0.0.1 换成模拟器网关）
  static String get compileTimeBaseUrl =>
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android &&
              baseUrl.contains('127.0.0.1'))
          ? baseUrl.replaceFirst('127.0.0.1', '10.0.2.2')
          : baseUrl;

  /// 真机调试时如果忘了改地址，给一次明确提示而不是静默超时。
  static String get effectiveBaseUrl => _override ?? compileTimeBaseUrl;

  static Uri uri(String path, [Map<String, String>? query]) {
    final Uri base = Uri.parse('$effectiveBaseUrl$path');
    return query == null ? base : base.replace(queryParameters: query);
  }

  /// 把用户输入的地址规整成 `http://host:port`，避免少写协议导致解析失败
  static String normalize(String raw) {
    String v = raw.trim();
    if (v.isEmpty) return v;
    if (!v.startsWith('http://') && !v.startsWith('https://')) {
      v = 'http://$v';
    }
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    // 只填了 IP/域名没填端口时补默认端口，省得用户还要记住 8080
    final Uri? parsed = Uri.tryParse(v);
    if (parsed != null && parsed.host.isNotEmpty && !parsed.hasPort) {
      v = '$v:8080';
    }
    return v;
  }

  static Future<void> loadOverride() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? saved = prefs.getString(_kOverride);
      if (saved != null && saved.trim().isNotEmpty) {
        _override = saved.trim();
      }
    } catch (_) {
      // 读不到就用编译期地址，不阻塞启动
    }
  }

  /// 传 null / 空串表示恢复默认
  static Future<void> setOverride(String? url) async {
    final prefs = await SharedPreferences.getInstance();
    final String trimmed = (url ?? '').trim();
    if (trimmed.isEmpty) {
      _override = null;
      await prefs.remove(_kOverride);
    } else {
      final String v = normalize(trimmed);
      _override = v;
      await prefs.setString(_kOverride, v);
    }
  }

  static const Duration timeout = Duration(seconds: 8);
}
