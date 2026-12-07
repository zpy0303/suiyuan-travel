import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:suiyuan_travel/models/models.dart';
import 'package:suiyuan_travel/services/recommendation_service.dart';

Spot makeSpot({
  required String id,
  required double km,
  SpotType type = SpotType.sight,
  double rating = 4.5,
  bool free = true,
}) {
  final s = Spot(
    id: id,
    name: id,
    type: type,
    free: free,
    priceLabel: free ? '免费' : '约 ¥30',
    latitude: 30.274085,
    longitude: 120.155070,
    address: '测试地址',
    openTime: '全天',
    description: '测试点位',
    tip: '以现场为准',
    image: 'assets/images/meadow.jpg',
    tags: <String>['测试'],
    facilities: <String>['测试'],
    rating: rating,
    ratingCount: 3,
  );
  s.distanceMeters = km * 1000;
  return s;
}

void main() {
  const service = RecommendationService();

  group('抽签半径筛选', () {
    final pool = <Spot>[
      makeSpot(id: 'a', km: 0.4),
      makeSpot(id: 'b', km: 1.9),
      makeSpot(id: 'c', km: 4.6),
      makeSpot(id: 'd', km: 9.2),
      makeSpot(id: 'e', km: 26.0),
    ];

    test('1km 内只保留 1km 以内的点位', () {
      final r = service.applyFilter(
          pool, FilterOptions(maxDistanceKm: 1));
      expect(r.map((Spot s) => s.id), <String>['a']);
    });

    test('2km / 5km / 10km 逐级放宽', () {
      List<String> ids(double km) => service
          .applyFilter(pool, FilterOptions(maxDistanceKm: km))
          .map((Spot s) => s.id)
          .toList();
      expect(ids(2), <String>['a', 'b']);
      expect(ids(5), <String>['a', 'b', 'c']);
      expect(ids(10), <String>['a', 'b', 'c', 'd']);
    });

    test('半径为 null 表示不限，全部保留', () {
      final r = service.applyFilter(pool, FilterOptions());
      expect(r.length, pool.length);
      expect(FilterOptions().unlimitedRadius, isTrue);
    });

    test('正好落在半径边界上算命中（只有大于才剔除）', () {
      final edge = <Spot>[makeSpot(id: 'edge', km: 5.0)];
      final r = service.applyFilter(edge, FilterOptions(maxDistanceKm: 5));
      expect(r.length, 1);
    });

    test('距离未知的点位不会被半径误杀', () {
      final unknown = makeSpot(id: 'unknown', km: 0);
      unknown.distanceMeters = null;
      final r = service.applyFilter(
          <Spot>[unknown], FilterOptions(maxDistanceKm: 1));
      expect(r.length, 1);
    });

    test('半径之外再抽必然落空', () {
      final picked = service.draw(
        pool: <Spot>[makeSpot(id: 'far', km: 8)],
        filter: FilterOptions(maxDistanceKm: 1),
      );
      expect(picked, isNull);
    });
  });

  group('半径档位', () {
    test('预设档位为 1 / 2 / 5 / 10 / 不限', () {
      expect(FilterOptions.radiusPresets,
          <double?>[1, 2, 5, 10, null]);
    });

    test('标签文案', () {
      expect(FilterOptions(maxDistanceKm: 2).radiusLabel, '2km 内');
      expect(FilterOptions(maxDistanceKm: null).radiusLabel, '不限范围');
      expect(FilterOptions(maxDistanceKm: null).radiusShortLabel, '不限');
    });

    test('档位命中判断用于 chip 选中态', () {
      final f = FilterOptions(maxDistanceKm: 5);
      expect(f.matchesRadius(5), isTrue);
      expect(f.matchesRadius(10), isFalse);
      expect(f.matchesRadius(null), isFalse);
      expect(FilterOptions().matchesRadius(null), isTrue);
    });
  });

  group('距离权重', () {
    test('同评分下近的点位被抽中次数明显更多', () {
      final near = makeSpot(id: 'near', km: 0.5);
      final far = makeSpot(id: 'far', km: 9.5);
      final f = FilterOptions(maxDistanceKm: 10);
      final rnd = Random(20261107);
      var nearWin = 0;
      for (var i = 0; i < 2000; i++) {
        final picked = service.draw(
            pool: <Spot>[near, far], filter: f, random: rnd);
        if (picked?.id == 'near') nearWin++;
      }
      // 近的权重约为远的 2 倍以上，给足随机波动余量
      expect(nearWin, greaterThan(1100));
    });

    test('小半径下距离依然有区分度（不会退化成纯随机）', () {
      final a = makeSpot(id: 'a', km: 0.1);
      final b = makeSpot(id: 'b', km: 0.95);
      final f = FilterOptions(maxDistanceKm: 1);
      final wa = service.weightFor(a, f,
          highRatedFirst: true, freeFirst: false);
      final wb = service.weightFor(b, f,
          highRatedFirst: true, freeFirst: false);
      expect(wa, greaterThan(wb));
    });
  });
}
