import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/amap_config.dart';
import '../models/models.dart';

/// 周边 POI 检索：高德 Web 服务 /v3/place/around。
///
/// 说明：
/// - Web 服务 Key 建议放在自己的后端代理，避免把 Key 打进客户端；此处直连仅为
///   便于本地跑通，生产请改成本服务的 /poi/around 接口。
/// - 高德 POI 不含「免费/收费」「实时余位」，这两项由 ParkingService 与自有后端补齐。
/// - 未配置 Web Key 时返回空列表，App 自动回退到 MockData 演示数据。
class PoiService {
  PoiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<List<Spot>> fetchNearby(
    LocationFix fix, {
    int radius = AmapConfig.defaultSearchRadiusMeters,
  }) async {
    if (!AmapConfig.isWebKeyConfigured) return <Spot>[];

    // 分三组并发查询再合并。
    // 如果用一个包含停车场的 types 串查一次，因为 sortrule=distance 且停车场
    // 密度极高，返回的前 20 条会几乎全是停车场，景点和露营地根本进不来。
    final batches = await Future.wait(<Future<List<Spot>>>[
      _queryOnce(fix, AmapConfig.poiTypesSights, radius),
      _queryOnce(fix, AmapConfig.poiTypesCamps, radius),
      _queryOnce(fix, AmapConfig.poiTypesParking, radius),
    ]);

    final Map<String, Spot> merged = <String, Spot>{};
    for (final batch in batches) {
      for (final spot in batch) {
        merged.putIfAbsent(spot.id, () => spot);
      }
    }
    return merged.values.toList()
      ..sort((Spot a, Spot b) => (a.distanceMeters ?? double.infinity)
          .compareTo(b.distanceMeters ?? double.infinity));
  }

  /// 单组类型查询；某一组失败不影响其它组。
  Future<List<Spot>> _queryOnce(
    LocationFix fix,
    String types,
    int radius,
  ) async {
    try {
      final uri = Uri.parse(AmapConfig.placeAroundUrl).replace(
        queryParameters: <String, String>{
          'key': AmapConfig.webServiceKey,
          'location':
              '${fix.longitude.toStringAsFixed(6)},${fix.latitude.toStringAsFixed(6)}',
          'radius': '$radius',
          'types': types,
          'sortrule': 'distance',
          'offset': '${AmapConfig.poiPageSize}',
          'page': '1',
          'extensions': 'all',
        },
      );

      final response =
          await _client.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return <Spot>[];

      final body = json.decode(utf8.decode(response.bodyBytes));
      if (body is! Map || body['status'] != '1') return <Spot>[];
      final pois = body['pois'];
      if (pois is! List) return <Spot>[];

      return pois
          .map((dynamic raw) => _toSpot(raw, fix))
          .whereType<Spot>()
          .toList();
    } catch (_) {
      // 单组失败静默跳过，其余分组仍可用
      return <Spot>[];
    }
  }

  Spot? _toSpot(dynamic raw, LocationFix fix) {
    final m = Map<String, dynamic>.from(raw as Map);
    final parts = (m['location']?.toString() ?? '').split(',');
    if (parts.length != 2) return null;
    final lng = double.tryParse(parts[0]);
    final lat = double.tryParse(parts[1]);
    if (lat == null || lng == null) return null;

    final biz = m['biz_ext'];
    final rating = biz is Map
        ? double.tryParse(biz['rating']?.toString() ?? '') ?? 4.2
        : 4.2;
    final cost = biz is Map ? biz['cost']?.toString() ?? '' : '';
    final free = cost.isEmpty || cost == '0' || cost == '0.00';

    String image = 'assets/images/meadow.jpg';
    var imageIsAsset = true;
    // 高德 POI 通常带多张实拍图，取前 3 张作为画廊；一张都没有才退回本地占位图。
    final List<String> gallery = <String>[];
    final photos = m['photos'];
    if (photos is List) {
      for (final dynamic photo in photos.take(3)) {
        final url = photo is Map ? photo['url']?.toString() ?? '' : '';
        if (url.startsWith('http')) gallery.add(url);
      }
    }
    if (gallery.isNotEmpty) {
      image = gallery.first;
      imageIsAsset = false;
    }

    final typeText = '${m['type'] ?? ''} ${m['typecode'] ?? ''} ${m['name'] ?? ''}';
    final type = _guessType(typeText);
    final distance = double.tryParse(m['distance']?.toString() ?? '') ??
        haversineMeters(fix.latitude, fix.longitude, lat, lng);

    final spot = Spot(
      id: m['id']?.toString() ?? 'amap_${lat.toStringAsFixed(5)}_$lng',
      name: m['name']?.toString() ?? '未命名地点',
      type: type,
      free: free,
      priceLabel: free ? '免费' : '约 ¥$cost',
      latitude: lat,
      longitude: lng,
      address: m['address']?.toString() ?? '详细地址以地图为准',
      openTime: '以现场公示为准',
      description: '来自高德地图的周边 ${type.label}，详细介绍与收费规则以现场公示为准。',
      tip: '出发前请再次确认开放时间、是否收费以及能否过夜。',
      image: image,
      imageIsAsset: imageIsAsset,
      tags: <String>[type.label, free ? '疑似免费' : '可能收费'],
      facilities: <String>['信息来自高德地图', '以现场为准'],
      rating: rating.clamp(3.5, 5.0).toDouble(),
      ratingCount: 0,
      overnight: null,
    );
    spot.distanceMeters = distance;
    spot.gallery = gallery.isEmpty ? <String>[image] : gallery;
    return spot;
  }

  SpotType _guessType(String text) {
    if (text.contains('停车') || text.contains('服务区') || text.contains('床车')) {
      return SpotType.van;
    }
    if (text.contains('露营') || text.contains('营地') || text.contains('野营')) {
      return SpotType.camp;
    }
    return SpotType.sight;
  }

  void dispose() => _client.close();
}
