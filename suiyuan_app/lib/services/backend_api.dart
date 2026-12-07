import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/backend_config.dart';
import '../models/models.dart';
import 'checkin_service.dart';
import 'parking_service.dart';

/// 失败类型。UI 需要区分「服务端说你密码错了」和「压根连不上服务器」，
/// 否则 iOS 未授权本地网络时只会显示一句笼统的网络异常，无从排查。
enum BackendErrorKind { server, timeout, connectFailed, parse }

class BackendException implements Exception {
  const BackendException(
    this.statusCode,
    this.message, {
    this.detail,
    this.kind = BackendErrorKind.server,
  });
  final int statusCode;
  final String message;

  /// 底层异常原文（如 errno 描述），只用于诊断展示
  final String? detail;
  final BackendErrorKind kind;

  bool get isNetworkIssue =>
      kind == BackendErrorKind.timeout || kind == BackendErrorKind.connectFailed;

  @override
  String toString() => 'BackendException($statusCode, ${kind.name}): $message';
}

/// 把底层异常压成一行，避免把整段栈塞进界面
String _short(Object err) {
  final s = err.toString().replaceAll(RegExp(r'\s+'), ' ');
  return s.length > 140 ? '${s.substring(0, 140)}…' : s;
}

/// 随缘旅行后端 API 客户端。
///
/// 同时实现 CheckinApi 与 ParkingRepository，让 AppState 可以在线/离线之间
/// 无感切换：在线时所有打卡、评价、拉踩、车位都落到 MySQL + Redis，
/// 离线时自动回退到内置演示数据，App 依然能玩。
class BackendApi implements CheckinApi, ParkingRepository {
  BackendApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final Random _random = Random();
  String? _token;
  String? _deviceId;
  bool online = false;

  static const String _kDeviceId = 'suiyuan_device_id';

  /// 由 AuthService 注入账号 token：有正式账号时不再走设备游客登录。
  void attachToken(String? token) {
    _token = (token == null || token.isEmpty) ? null : token;
    online = _token != null;
  }

  bool get hasToken => _token != null && _token!.isNotEmpty;

  /// 游客（设备）登录。返回服务端建好的游客用户，供 AppState 记为当前身份。
  Future<Map<String, dynamic>?> init() async {
    if (hasToken) {
      online = true;
      return null;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      _deviceId = prefs.getString(_kDeviceId);
      if (_deviceId == null || _deviceId!.isEmpty) {
        _deviceId = 'dev-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(9999)}';
        await prefs.setString(_kDeviceId, _deviceId!);
      }
      final res = await _request('POST', '/api/auth/device', body: <String, dynamic>{
        'deviceId': _deviceId,
        'nickname': '随缘旅人',
      });
      _token = res['token']?.toString();
      online = _token != null && _token!.isNotEmpty;
      final raw = res['user'];
      return raw is Map ? Map<String, dynamic>.from(raw) : null;
    } catch (_) {
      online = false;
      return null;
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    bool auth = false,
  }) async {
    final uri = BackendConfig.uri(path, query);
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (auth && _token != null) {
      headers['Authorization'] = 'Bearer $_token';
    }
    final encoded = body == null ? null : json.encode(body);

    late http.Response response;
    try {
      switch (method) {
        case 'GET':
          response = await _client
              .get(uri, headers: headers)
              .timeout(BackendConfig.timeout);
          break;
        case 'POST':
          response = await _client
              .post(uri, headers: headers, body: encoded)
              .timeout(BackendConfig.timeout);
          break;
        case 'PUT':
          response = await _client
              .put(uri, headers: headers, body: encoded)
              .timeout(BackendConfig.timeout);
          break;
        case 'DELETE':
          response = await _client
              .delete(uri, headers: headers)
              .timeout(BackendConfig.timeout);
          break;
        default:
          throw BackendException(0, '不支持的请求方法 $method');
      }
    } on TimeoutException {
      // 超时通常是「地址能到但服务没响应」，和连不上要分开说
      throw BackendException(
        -1,
        '连接超时',
        kind: BackendErrorKind.timeout,
        detail: '${BackendConfig.timeout.inSeconds}s',
      );
    } catch (err) {
      // 连不上时 http 只抛 ClientException，真正的 errno 藏在 message 里。
      // iOS 上常见的两种：Permission denied（未授权本地网络）、
      // No route to host / Connection refused（不同 Wi-Fi 或后端没启动）。
      throw BackendException(
        -2,
        '连不上服务器',
        kind: BackendErrorKind.connectFailed,
        detail: _short(err),
      );
    }

    Map<String, dynamic> decoded;
    try {
      decoded = json.decode(utf8.decode(response.bodyBytes))
          as Map<String, dynamic>;
    } catch (_) {
      throw BackendException(response.statusCode, '响应不是合法 JSON');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw BackendException(
        response.statusCode,
        decoded['message']?.toString() ?? '请求失败',
      );
    }
    return decoded;
  }

  // ---------------------------------------------------------------- 点位
  Future<List<Spot>> fetchNearby({
    required double lat,
    required double lng,
    FilterOptions? filter,
    SortMode sort = SortMode.rating,
  }) async {
    final f = filter ?? FilterOptions();
    final q = <String, String>{
      'lat': lat.toStringAsFixed(6),
      'lng': lng.toStringAsFixed(6),
      // 不限半径时给后端一个足够大的上限，而不是让字段缺省
      'radius': (f.effectiveMaxKm * 1000).round().toString(),
      'sort': sort.name,
      if (f.type != null) 'type': f.type!.name,
      if (f.cost == CostMode.freeOnly) 'freeOnly': '1',
      if (f.parkingOnly) 'parkingOnly': '1',
    };
    final res = await _request('GET', '/api/spots/nearby', query: q);
    final list = res['spots'] as List<dynamic>? ?? <dynamic>[];
    return list
        .map((dynamic e) =>
            _spotFromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<Spot?> fetchSpot(String id) async {
    try {
      final res = await _request('GET', '/api/spots/$id');
      final raw = res['spot'];
      return raw == null
          ? null
          : _spotFromJson(Map<String, dynamic>.from(raw as Map));
    } catch (_) {
      return null;
    }
  }

  Spot _spotFromJson(Map<String, dynamic> j) {
    final parking = j['parking'];
    final spot = Spot(
      id: j['id']?.toString() ?? '',
      name: j['name']?.toString() ?? '',
      type: _parseType(j['type']?.toString()),
      free: j['free'] == true,
      priceLabel: j['priceLabel']?.toString() ?? '免费',
      latitude: (j['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (j['longitude'] as num?)?.toDouble() ?? 0,
      address: j['address']?.toString() ?? '',
      openTime: j['openTime']?.toString() ?? '以现场公示为准',
      description: j['description']?.toString() ?? '',
      tip: j['tip']?.toString() ?? '',
      image: j['image']?.toString() ?? '',
      imageIsAsset: j['imageIsAsset'] == true,
      tags: _stringList(j['tags']),
      facilities: _stringList(j['facilities']),
      overnight: j['overnight'] is bool ? j['overnight'] as bool : null,
      rating: (j['rating'] as num?)?.toDouble() ?? 4.5,
      ratingCount: (j['ratingCount'] as num?)?.toInt() ?? 0,
      parking: parking == null
          ? null
          : ParkingInfo(
              available: (parking['available'] as num?)?.toInt() ?? 0,
              total: (parking['total'] as num?)?.toInt() ?? 0,
              updatedAt: DateTime.tryParse(
                      parking['updatedAt']?.toString() ?? '') ??
                  DateTime.now(),
            ),
    );
    spot.distanceMeters = (j['distanceMeters'] as num?)?.toDouble();
    spot.gallery = _stringList(j['gallery']);
    if (spot.gallery.isEmpty) spot.gallery = <String>[spot.image];
    return spot;
  }

  SpotType _parseType(String? v) {
    switch (v) {
      case 'camp':
        return SpotType.camp;
      case 'van':
        return SpotType.van;
      default:
        return SpotType.sight;
    }
  }

  List<String> _stringList(dynamic v) =>
      v is List ? v.map((dynamic e) => e.toString()).toList() : <String>[];

  // ---------------------------------------------------------------- 评价
  Future<List<Review>> fetchReviews(
    String spotId, {
    String filter = 'all',
    bool reveal = false,
  }) async {
    final q = <String, String>{'filter': filter};
    if (reveal) q['reveal'] = '1';
    final res = await _request('GET', '/api/spots/$spotId/reviews',
        query: q, auth: true);
    final list = res['reviews'] as List<dynamic>? ?? <dynamic>[];
    return list
        .map((dynamic e) =>
            _reviewFromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Review _reviewFromJson(Map<String, dynamic> j) {
    // 服务端已折叠的评价不返回正文，客户端只渲染折叠提示
    if (j['hidden'] == true && j['text'] == null) {
      return Review(
        id: j['id']?.toString() ?? '',
        user: '',
        colorValue: 0xFF9AA99E,
        text: '',
        dateLabel: '',
        stars: 0,
        verified: false,
        dislikes: (j['dislikes'] as num?)?.toInt() ?? 0,
        serverHidden: true,
      );
    }
    return Review(
      id: j['id']?.toString() ?? '',
      user: j['user']?.toString() ?? '随缘旅人',
      colorValue: _parseColor(j['colorValue']?.toString()),
      text: j['text']?.toString() ?? '',
      dateLabel: j['dateLabel']?.toString() ?? '',
      stars: (j['stars'] as num?)?.toInt() ?? 5,
      verified: j['verified'] == true,
      photos: _stringList(j['photos']),
      likes: (j['likes'] as num?)?.toInt() ?? 0,
      dislikes: (j['dislikes'] as num?)?.toInt() ?? 0,
      mine: j['mine'] == true,
      serverHidden: j['hidden'] == true,
    );
  }

  int _parseColor(String? hex) {
    if (hex == null) return 0xFF5B8F72;
    final cleaned = hex.replaceFirst('#', '');
    return int.tryParse('FF$cleaned', radix: 16) ?? 0xFF5B8F72;
  }

  Future<Review?> addReview({
    required String spotId,
    required int stars,
    required String text,
    List<String> photos = const <String>[],
  }) async {
    final res = await _request('POST', '/api/reviews', auth: true,
        body: <String, dynamic>{
          'spotId': spotId,
          'stars': stars,
          'content': text,
          'photos': photos,
        });
    final raw = res['review'];
    return raw == null
        ? null
        : _reviewFromJson(Map<String, dynamic>.from(raw as Map));
  }

  Future<Map<String, dynamic>> voteReview(String reviewId,
      {required bool down}) async {
    return _request('POST', '/api/reviews/$reviewId/vote', auth: true,
        body: <String, dynamic>{'vote': down ? 'down' : 'up'});
  }

  Future<void> syncFavorite(String spotId, {required bool add}) async {
    await _request(add ? 'POST' : 'DELETE',
        '/api/me/favorites/$spotId', auth: true);
  }

  // ---------------------------------------------------------------- CheckinApi
  @override
  Future<CheckinVerdict> submit({
    required Spot spot,
    required LocationFix fix,
    required double clientDistance,
  }) async {
    final res = await _request('POST', '/api/checkins', auth: true,
        body: <String, dynamic>{
          'spotId': spot.id,
          'location': fix.toJson(),
          'nonce': '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(99999)}',
        });
    return CheckinVerdict(
      approved: res['approved'] == true,
      reason: res['reason']?.toString() ?? '位置校验未通过',
      proofCode: res['proofCode']?.toString(),
      serverDistance: (res['distance'] as num?)?.toDouble(),
    );
  }

  // ---------------------------------------------------------------- ParkingRepository
  @override
  Future<ParkingInfo?> fetch(String spotId) async {
    try {
      final res = await _request('GET', '/api/parking/$spotId');
      final p = res['parking'];
      if (p == null) return null;
      return ParkingInfo(
        available: (p['available'] as num?)?.toInt() ?? 0,
        total: (p['total'] as num?)?.toInt() ?? 0,
        updatedAt:
            DateTime.tryParse(p['updatedAt']?.toString() ?? '') ??
                DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> me() async {
    try {
      return await _request('GET', '/api/me', auth: true);
    } catch (_) {
      return null;
    }
  }

  void dispose() => _client.close();
}

/// 在线走后端、离线走本地演示：打卡
class RoutingCheckinApi implements CheckinApi {
  const RoutingCheckinApi(this.remote, this.fallback);

  final BackendApi remote;
  final CheckinApi fallback;

  @override
  Future<CheckinVerdict> submit({
    required Spot spot,
    required LocationFix fix,
    required double clientDistance,
  }) async {
    if (remote.online) {
      try {
        return await remote.submit(
          spot: spot,
          fix: fix,
          clientDistance: clientDistance,
        );
      } catch (_) {
        // 网络异常时退回本地严格校验，仍然只认真实定位
      }
    }
    return fallback.submit(
      spot: spot,
      fix: fix,
      clientDistance: clientDistance,
    );
  }
}

/// 在线走后端、离线走本地演示：车位
class RoutingParkingRepository implements ParkingRepository {
  const RoutingParkingRepository(this.remote, this.fallback);

  final BackendApi remote;
  final ParkingRepository fallback;

  @override
  Future<ParkingInfo?> fetch(String spotId) async {
    if (remote.online) {
      final value = await remote.fetch(spotId);
      if (value != null) return value;
    }
    return fallback.fetch(spotId);
  }
}
