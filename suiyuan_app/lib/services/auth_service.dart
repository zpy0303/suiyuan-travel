import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/backend_config.dart';
import '../models/models.dart';

/// 账号相关错误：message 直接可展示给用户。
class AuthException implements Exception {
  const AuthException(this.message, {this.code, this.statusCode = 0});
  final String message;
  final String? code;
  final int statusCode;

  /// 账号不存在 → 前端可以直接引导到「注册」
  bool get noAccount => code == 'NO_ACCOUNT';

  @override
  String toString() => message;
}

/// 账号体系：手机号 / 自定义账号名注册登录。
///
/// 与 [BackendApi] 的区别：这里只管「身份」，业务请求的 token 由 BackendApi
/// 统一携带，避免两处各存一份 token 导致状态不一致。
class AuthService {
  AuthService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String? _token;
  AuthUser? user;

  static const String _kToken = 'suiyuan_auth_token';
  static const String _kUser = 'suiyuan_auth_user';

  String? get token => _token;
  bool get loggedIn => _token != null && _token!.isNotEmpty;

  /// 启动时恢复会话：本地有 token 就拿去问服务端，token 失效则清掉。
  /// 不直接信任本地缓存，否则改了密码/被拉黑后仍然显示已登录。
  Future<AuthUser?> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_kToken);
    if (token == null || token.isEmpty) return null;
    _token = token;

    final cached = _readCachedUser(prefs);
    try {
      final res = await _get('/api/auth/me', auth: true);
      final fresh = AuthUser.fromJson(
          Map<String, dynamic>.from(res['user'] as Map));
      user = fresh;
      await prefs.setString(_kUser, json.encode(_userToJson(fresh)));
      return fresh;
    } on AuthException catch (e) {
      if (e.statusCode == 401) {
        await clearSession();
        return null;
      }
      // 网络不可用（statusCode == 0）时先用缓存，App 仍可离线使用
      user = cached;
      return cached;
    } catch (_) {
      user = cached;
      return cached;
    }
  }

  Future<AuthUser> register({
    required String account,
    required String accountType,
    required String password,
    String? nickname,
  }) async {
    final res = await _post('/api/auth/register', <String, dynamic>{
      'account': account,
      'type': accountType,
      'password': password,
      if (nickname != null && nickname.trim().isNotEmpty)
        'nickname': nickname.trim(),
    }, auth: true); // 带旧 token：已登录的游客注册时升级原账号
    return _accept(res);
  }

  Future<AuthUser> login({
    required String account,
    required String password,
  }) async {
    final res = await _post('/api/auth/login', <String, dynamic>{
      'account': account,
      'password': password,
    });
    return _accept(res);
  }

  /// 账号名 / 手机号是否可用（注册前实时校验）
  Future<bool> isAvailable(String account, {String type = 'auto'}) async {
    if (account.trim().isEmpty) return false;
    try {
      final res = await _get('/api/auth/available'
          '?account=${Uri.encodeQueryComponent(account.trim())}&type=$type');
      return res['available'] == true;
    } catch (_) {
      return true; // 网络异常时不拦用户，交给提交时的服务端校验
    }
  }

  Future<void> logout() async {
    if (loggedIn) {
      try {
        await _post('/api/auth/logout', const <String, dynamic>{}, auth: true);
      } catch (_) {
        // 服务端不可达也要能退出本地会话
      }
    }
    await clearSession();
  }

  Future<AuthUser> updateProfile({String? nickname, String? bio}) async {
    final res = await _put('/api/auth/profile', <String, dynamic>{
      if (nickname != null) 'nickname': nickname,
      if (bio != null) 'bio': bio,
    });
    final fresh = AuthUser.fromJson(
        Map<String, dynamic>.from(res['user'] as Map));
    user = fresh;
    await _persist(fresh);
    return fresh;
  }

  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    await _post('/api/auth/password', <String, dynamic>{
      'oldPassword': oldPassword,
      'newPassword': newPassword,
    }, auth: true);
  }

  Future<void> clearSession() async {
    _token = null;
    user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kToken);
    await prefs.remove(_kUser);
  }

  // ------------------------------------------------------------ 内部

  AuthUser _accept(Map<String, dynamic> res) {
    final token = res['token']?.toString();
    final raw = res['user'];
    if (token == null || token.isEmpty || raw is! Map) {
      throw const AuthException('登录响应异常，请稍后重试');
    }
    _token = token;
    final u = AuthUser.fromJson(Map<String, dynamic>.from(raw));
    user = u;
    _persist(u, token: token);
    return u;
  }

  Future<void> _persist(AuthUser u, {String? token}) async {
    final prefs = await SharedPreferences.getInstance();
    if (token != null) await prefs.setString(_kToken, token);
    await prefs.setString(_kUser, json.encode(_userToJson(u)));
  }

  AuthUser? _readCachedUser(SharedPreferences prefs) {
    final raw = prefs.getString(_kUser);
    if (raw == null || raw.isEmpty) return null;
    try {
      return AuthUser.fromJson(
          Map<String, dynamic>.from(json.decode(raw) as Map));
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _userToJson(AuthUser u) => <String, dynamic>{
        'id': u.id,
        'nickname': u.nickname,
        'username': u.username,
        'phone': u.phone,
        'avatarColor': u.avatarColor,
        'reputation': u.reputation,
        'isGuest': u.isGuest,
        'accountType': u.accountType,
        'phoneVerified': u.phoneVerified,
      };

  Map<String, String> _headers({bool auth = false}) => <String, String>{
        'Content-Type': 'application/json',
        if (auth && _token != null) 'Authorization': 'Bearer $_token',
      };

  Future<Map<String, dynamic>> _get(String path, {bool auth = false}) => _send(
        () => _client.get(BackendConfig.uri(path), headers: _headers(auth: auth)),
      );

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    bool auth = false,
  }) =>
      _send(
        () => _client.post(
          BackendConfig.uri(path),
          headers: _headers(auth: auth),
          body: json.encode(body),
        ),
      );

  Future<Map<String, dynamic>> _put(
    String path,
    Map<String, dynamic> body,
  ) =>
      _send(
        () => _client.put(
          BackendConfig.uri(path),
          headers: _headers(auth: true),
          body: json.encode(body),
        ),
      );

  /// 统一收口网络异常：http 包只会抛 ClientException，真正原因（未授权本地
  /// 网络 / 不同 Wi-Fi / 后端未启动）藏在 message 里，必须翻译成人话，
  /// 否则真机上只能看到一句「连不上服务器」，无从排查。
  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
  ) async {
    try {
      return _decode(await request().timeout(BackendConfig.timeout));
    } on AuthException {
      rethrow;
    } on TimeoutException {
      throw AuthException(
        '连接超时（${BackendConfig.effectiveBaseUrl}）',
        code: 'NET_TIMEOUT',
      );
    } catch (err) {
      throw AuthException(_connectHint(err), code: 'NET_CONNECT');
    }
  }

  String _connectHint(Object err) {
    final String raw = err.toString();
    final String low = raw.toLowerCase();
    final String base = BackendConfig.effectiveBaseUrl;

    // iOS 14+ 未授权「本地网络」时，连接局域网 IP 会被直接拒绝
    if (low.contains('permission') ||
        low.contains('operation not permitted') ||
        low.contains('not allowed')) {
      return '系统拦住了本地网络访问。请打开 设置 → 随缘旅行 → 本地网络，再回来重试（$base）';
    }
    if (low.contains('refused')) {
      return '服务器拒绝连接，后端可能没在运行（$base）';
    }
    if (low.contains('no route to host') ||
        low.contains('unreachable') ||
        low.contains('network is down')) {
      return '手机和电脑不在同一个网络，请连同一个 Wi-Fi（$base）';
    }
    if (low.contains('timed out') || low.contains('timeout')) {
      return '连接超时（$base）';
    }
    final String detail =
        raw.replaceAll(RegExp(r'\s+'), ' ').split('Original error').first;
    final String short =
        detail.length > 90 ? '${detail.substring(0, 90)}…' : detail;
    return '连不上服务器（$base）\n$short';
  }

  Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic> body = const <String, dynamic>{};
    try {
      body = json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      // 交给下面的状态码处理
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    throw AuthException(
      body['message']?.toString() ?? _fallbackMessage(res.statusCode),
      code: body['code']?.toString(),
      statusCode: res.statusCode,
    );
  }

  String _fallbackMessage(int status) {
    if (status == 401) return '账号或密码不正确';
    if (status >= 500) return '服务器开小差了，请稍后重试';
    return '请求失败（$status）';
  }

  void dispose() => _client.close();
}
