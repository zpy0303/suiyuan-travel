import 'package:flutter_test/flutter_test.dart';
import 'package:suiyuan_travel/utils/coord_transform.dart';

/// 坐标纠偏是定位链路上最容易静默出错的一环：
/// 一旦 WGS-84 直接当 GCJ-02 用，地图蓝点会偏 300~800 米，
/// 200 米打卡围栏会全部误判成「未到达」，而且没有任何报错。
/// 这里用可重复验证的性质把行为钉死。
void main() {
  group('CoordTransform', () {
    test('境外坐标不做偏移', () {
      // 东京塔附近
      final (lat, lng) = CoordTransform.wgs84ToGcj02(35.658581, 139.745433);
      expect(lat, closeTo(35.658581, 1e-9));
      expect(lng, closeTo(139.745433, 1e-9));
    });

    test('国内坐标 WGS-84 → GCJ-02 偏移量在 100~900 米之间', () {
      // 北京天安门
      const wgsLat = 39.908692;
      const wgsLng = 116.397477;
      final (lat, lng) = CoordTransform.wgs84ToGcj02(wgsLat, wgsLng);

      expect(lat, isNot(closeTo(wgsLat, 1e-9)));
      expect(lng, isNot(closeTo(wgsLng, 1e-9)));

      final shift = CoordTransform.distanceMeters(wgsLat, wgsLng, lat, lng);
      expect(shift, greaterThan(100));
      expect(shift, lessThan(900));
    });

    test('GCJ-02 → WGS-84 反解可收敛回原值', () {
      const wgsLat = 30.274085;
      const wgsLng = 120.155070;
      final (gLat, gLng) = CoordTransform.wgs84ToGcj02(wgsLat, wgsLng);
      final (backLat, backLng) = CoordTransform.gcj02ToWgs84(gLat, gLng);

      // 0.1 米以内即满足打卡精度要求
      final err = CoordTransform.distanceMeters(backLat, backLng, wgsLat, wgsLng);
      expect(err, lessThan(0.1));
    });

    test('距离计算与 Haversine 基准一致', () {
      // 杭州黄龙体育中心 → 西湖断桥，直线约 1.8 公里
      final d = CoordTransform.distanceMeters(
        30.274085,
        120.155070,
        30.259100,
        120.148700,
      );
      expect(d, greaterThan(1500));
      expect(d, lessThan(2500));
    });

    test('同一坐标距离为 0', () {
      final d = CoordTransform.distanceMeters(
        30.0,
        120.0,
        30.0,
        120.0,
      );
      expect(d, closeTo(0, 1e-6));
    });
  });
}
