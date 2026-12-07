// 纯逻辑单元测试：不启动 App，避免测试环境里触发定位权限与原生插件。
// 运行： flutter test
import 'package:flutter_test/flutter_test.dart';

import 'package:suiyuan_travel/data/mock_data.dart';
import 'package:suiyuan_travel/models/models.dart';
import 'package:suiyuan_travel/services/recommendation_service.dart';

void main() {
  group('Haversine 距离', () {
    test('同一点距离为 0', () {
      expect(
        haversineMeters(30.25981, 120.12874, 30.25981, 120.12874),
        closeTo(0, 0.001),
      );
    });

    test('纬度相差 1 度约 111 km', () {
      final d = haversineMeters(30.0, 120.0, 31.0, 120.0);
      expect(d, inInclusiveRange(110000, 112000));
    });
  });

  group('评价自动隐藏规则', () {
    Review makeReview(int likes, int dislikes) => Review(
          id: 'r',
          user: '测试用户',
          colorValue: 0xFF276B4F,
          text: '一条用于验证规则的评价',
          dateLabel: '昨天',
          stars: 5,
          verified: true,
          likes: likes,
          dislikes: dislikes,
        );

    test('踩数达阈值且明显多于赞时隐藏', () {
      expect(makeReview(9, 34).isHidden, isTrue);
    });

    test('未达阈值不隐藏', () {
      expect(makeReview(14, 19).isHidden, isFalse);
    });

    test('少量踩票不能压掉高赞评价', () {
      expect(makeReview(200, 25).isHidden, isFalse);
    });
  });

  group('随缘推荐', () {
    const service = RecommendationService();

    test('五星分布合计 100%', () {
      for (final rating in <double>[3.5, 4.0, 4.5, 4.9, 5.0]) {
        final distribution = service.ratingDistribution(rating);
        expect(distribution.reduce((int a, int b) => a + b), 100);
      }
    });

    test('只看免费时过滤掉收费点位', () {
      final result = service.applyFilter(
        MockData.load(),
        FilterOptions(cost: CostMode.freeOnly),
      );
      expect(result, isNotEmpty);
      expect(result.every((Spot s) => s.free), isTrue);
    });

    test('评分优先排序结果降序', () {
      final result = service.applySort(MockData.load(), SortMode.rating);
      for (var i = 1; i < result.length; i++) {
        expect(result[i - 1].rating >= result[i].rating, isTrue);
      }
    });

    test('高分点位权重更高', () {
      final spots = MockData.load();
      final high = spots.reduce(
          (Spot a, Spot b) => a.rating >= b.rating ? a : b);
      final low = spots.reduce(
          (Spot a, Spot b) => a.rating <= b.rating ? a : b);
      final filter = FilterOptions();
      final wHigh = service.weightFor(high, filter,
          highRatedFirst: true, freeFirst: false);
      final wLow = service.weightFor(low, filter,
          highRatedFirst: true, freeFirst: false);
      expect(wHigh > wLow, isTrue);
    });
  });
}
