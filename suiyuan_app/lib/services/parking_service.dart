import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../models/models.dart';

/// 实时停车位数据仓库。
///
/// 高德地图不提供「当前可用车位 / 是否收费」这类动态数据，必须由自有服务提供：
/// 场地方 IoT 地磁或道闸、运营后台录入、用户到场上报三者结合，并强制带更新时间。
abstract class ParkingRepository {
  Future<ParkingInfo?> fetch(String spotId);
}

/// 本地演示实现：刷新时小幅波动余位并重置更新时间。
class MockParkingRepository implements ParkingRepository {
  MockParkingRepository(List<Spot> spots)
      : _cache = <String, ParkingInfo>{
          for (final s in spots)
            if (s.parking != null) s.id: s.parking!,
        };

  final Map<String, ParkingInfo> _cache;
  final Random _random = Random();

  @override
  Future<ParkingInfo?> fetch(String spotId) async {
    await Future<void>.delayed(const Duration(milliseconds: 320));
    final info = _cache[spotId];
    if (info == null) return null;
    final delta = _random.nextInt(7) - 3;
    info.available = (info.available + delta).clamp(0, info.total).toInt();
    info.updatedAt = DateTime.now();
    return info;
  }
}

/// 生产实现：自有后端 GET /parking/{spotId}
/// 返回 {"available":12,"total":30,"updatedAt":"2026-11-06T08:30:00+08:00"}
class BackendParkingRepository implements ParkingRepository {
  BackendParkingRepository({required this.baseUrl, http.Client? client})
      : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  @override
  Future<ParkingInfo?> fetch(String spotId) async {
    final response = await _client
        .get(Uri.parse('$baseUrl/parking/$spotId'))
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;
    final body = json.decode(utf8.decode(response.bodyBytes))
        as Map<String, dynamic>;
    if (body['total'] == null) return null;
    return ParkingInfo(
      available: (body['available'] as num?)?.toInt() ?? 0,
      total: (body['total'] as num).toInt(),
      updatedAt: DateTime.tryParse(body['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
