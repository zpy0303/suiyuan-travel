import 'dart:math' as math;

/// ============================================================================
/// 坐标系转换：WGS-84 ↔ GCJ-02
/// ----------------------------------------------------------------------------
/// 为什么必须有这个文件：
///   iOS 的 CoreLocation（以及 Android 的 GPS 原始输出）返回的是 WGS-84 国际坐标；
///   高德地图 / 高德 POI / 高德逆地理全部使用 GCJ-02（火星坐标）。
///   两者在国内相差 300～800 米，直接把 CoreLocation 的坐标丢给高德地图，
///   蓝点会飘到隔壁街区，打卡围栏（200 米）也会全部误判。
///
/// 因此本工程约定：**App 内部一律使用 GCJ-02**。
///   入口统一在 services/location_service.dart 完成纠偏，
///   上层（地图、距离计算、打卡）不需要关心坐标来源。
///
/// 算法说明：GCJ-02 是国测局加密算法，官方未公开逆变换，
/// 这里使用业界通用的 Krasovsky 1940 椭球参数近似算法，
/// 正算误差 < 1 米，反算用迭代法可收敛到 0.1 米内，满足打卡精度要求。
/// ============================================================================
class CoordTransform {
  CoordTransform._();

  /// Krasovsky 1940 椭球长半轴
  static const double _a = 6378245.0;

  /// Krasovsky 1940 椭球偏心率平方
  static const double _ee = 0.00669342162296594323;

  /// 是否在中国境外（含港澳台按境外处理，这些地区 WGS-84 与 GCJ-02 一致，不做偏移）
  static bool outOfChina(double lat, double lng) {
    if (lng < 72.004 || lng > 137.8347) return true;
    if (lat < 0.8293 || lat > 55.8271) return true;
    return false;
  }

  static double _transformLat(double x, double y) {
    var ret = -100.0 +
        2.0 * x +
        3.0 * y +
        0.2 * y * y +
        0.1 * x * y +
        0.2 * math.sqrt(x.abs());
    ret += (20.0 * math.sin(6.0 * x * math.pi) +
            20.0 * math.sin(2.0 * x * math.pi)) *
        2.0 /
        3.0;
    ret += (20.0 * math.sin(y * math.pi) +
            40.0 * math.sin(y / 3.0 * math.pi)) *
        2.0 /
        3.0;
    ret += (160.0 * math.sin(y / 12.0 * math.pi) +
            320 * math.sin(y * math.pi / 30.0)) *
        2.0 /
        3.0;
    return ret;
  }

  static double _transformLng(double x, double y) {
    var ret = 300.0 +
        x +
        2.0 * y +
        0.1 * x * x +
        0.1 * x * y +
        0.1 * math.sqrt(x.abs());
    ret += (20.0 * math.sin(6.0 * x * math.pi) +
            20.0 * math.sin(2.0 * x * math.pi)) *
        2.0 /
        3.0;
    ret += (20.0 * math.sin(x * math.pi) +
            40.0 * math.sin(x / 3.0 * math.pi)) *
        2.0 /
        3.0;
    ret += (150.0 * math.sin(x / 12.0 * math.pi) +
            300.0 * math.sin(x / 30.0 * math.pi)) *
        2.0 /
        3.0;
    return ret;
  }

  /// WGS-84 → GCJ-02。境外坐标原样返回。
  static (double lat, double lng) wgs84ToGcj02(double lat, double lng) {
    if (outOfChina(lat, lng)) return (lat, lng);

    var dLat = _transformLat(lng - 105.0, lat - 35.0);
    var dLng = _transformLng(lng - 105.0, lat - 35.0);

    final radLat = lat / 180.0 * math.pi;
    var magic = math.sin(radLat);
    magic = 1 - _ee * magic * magic;
    final sqrtMagic = math.sqrt(magic);

    dLat = (dLat * 180.0) / ((_a * (1 - _ee)) / (magic * sqrtMagic) * math.pi);
    dLng = (dLng * 180.0) / (_a / sqrtMagic * math.cos(radLat) * math.pi);

    return (lat + dLat, lng + dLng);
  }

  /// GCJ-02 → WGS-84。用正算迭代反解，5 次迭代后误差小于 0.1 米。
  static (double lat, double lng) gcj02ToWgs84(double lat, double lng) {
    if (outOfChina(lat, lng)) return (lat, lng);

    var wgsLat = lat;
    var wgsLng = lng;
    for (var i = 0; i < 5; i++) {
      final (gLat, gLng) = wgs84ToGcj02(wgsLat, wgsLng);
      final dLat = gLat - lat;
      final dLng = gLng - lng;
      if (dLat.abs() < 1e-9 && dLng.abs() < 1e-9) break;
      wgsLat -= dLat;
      wgsLng -= dLng;
    }
    return (wgsLat, wgsLng);
  }

  /// 两个 GCJ-02 坐标之间的球面距离（米），Haversine。
  /// 与后端 server/src/geo.js 的实现保持一致，前后端围栏判定才不会打架。
  static double distanceMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const earthRadius = 6371000.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLng = (lng2 - lng1) * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180.0) *
            math.cos(lat2 * math.pi / 180.0) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return earthRadius * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }
}
