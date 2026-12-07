import 'dart:io' show Platform;

import 'package:amap_flutter_base/amap_flutter_base.dart';

import 'amap_keys.dart';

/// ============================================================================
/// 高德开放平台接入清单（随缘旅行 · iOS / Android 双端）
/// ----------------------------------------------------------------------------
/// 1. 到 https://console.amap.com/dev/key/app 创建应用，分别申请 3 个 Key：
///    - Android 平台 Key：绑定包名 com.suiyuan.travel 与发布/调试证书的 SHA1
///    - iOS 平台 Key：绑定 Bundle ID com.suiyuan.travel
///    - Web 服务 Key：用于 /v3/place/around 周边 POI 搜索（服务端调用更安全）
/// 2. 用 --dart-define 注入，避免把 Key 硬编码进仓库：
///    flutter run --dart-define=AMAP_ANDROID_KEY=xxx \
///                --dart-define=AMAP_IOS_KEY=yyy \
///                --dart-define=AMAP_WEB_KEY=zzz
///    本机 install_device.sh 会自动从 .amap.env 读取并注入，无需手敲。
/// 3. Android 原生配置见 android/app/src/main/AndroidManifest.xml 与
///    android/app/build.gradle：定位权限、APSService、com.amap.api.v2.apikey、
///    以及 3DMap / Location / Search SDK 依赖。
/// 4. iOS 原生配置见 ios/Podfile 与 ios/Runner/Info.plist：
///    AMap3DMap / AMapLocation / AMapSearch / AMapFoundation 的 pod 引入、
///    NSLocationWhenInUseUsageDescription 等隐私描述。
/// 5. 隐私合规：高德 SDK 3.0 起必须调用隐私接口，否则地图白屏 / 定位无回调。
///    本工程在 main.dart（定位）与 map_screen.dart（地图）都已处理；正式上架前
///    请把「用户已同意隐私政策」改成真实的弹窗结果，不要无条件写 true。
/// 6. 审图号：使用高德地图必须对外透出审图号，profile_screen.dart 已通过
///    AMapController.getMapContentApprovalNumber() 读取并展示。
/// 7. 实时停车位、收费规则不属于高德 POI 数据，需要自有后端 / 场地方 IoT /
///    用户众包上报，见 services/parking_service.dart。
/// ============================================================================
class AmapConfig {
  AmapConfig._();

  static const String androidKey = String.fromEnvironment(
    'AMAP_ANDROID_KEY',
    defaultValue: AmapKeys.android,
  );
  static const String iosKey = String.fromEnvironment(
    'AMAP_IOS_KEY',
    defaultValue: AmapKeys.ios,
  );
  static const String webServiceKey = String.fromEnvironment(
    'AMAP_WEB_KEY',
    defaultValue: AmapKeys.web,
  );

  /// 是否启用高德定位 SDK。
  ///
  /// 默认关闭：系统定位（CoreLocation）不需要任何 Key，永远可用。
  /// 高德定位 Key 无效时 SDK 静默不回调，会把「定位中」状态永久卡住，
  /// 因此不让它成为定位链路的关键依赖。需要室内基站定位或省电定位时再打开，
  /// 并要求同时提供有效的 iOS / Android Key。
  static const bool useAmapLocation = false;

  /// 传给 AMapWidget.apiKey 的双端 Key（优先级高于原生端配置）。
  static const AMapApiKey mapApiKey = AMapApiKey(
    androidKey: androidKey,
    iosKey: iosKey,
  );

  /// 隐私合规声明：必须三项都为 true，否则高德地图白屏。
  /// 正式版本应依据真实隐私弹窗的用户同意结果动态构造。
  static const AMapPrivacyStatement privacyStatement = AMapPrivacyStatement(
    hasContains: true,
    hasShow: true,
    hasAgree: true,
  );

  /// 高德 Web 服务周边搜索
  static const String placeAroundUrl =
      'https://restapi.amap.com/v3/place/around';

  /// 打卡电子围栏半径（米）。最终判定必须在服务端完成。
  static const double checkinFenceMeters = 200;

  /// 允许的定位精度上限，超过则拒绝打卡（防止粗略基站定位蒙混过关）。
  static const double maxAcceptableAccuracyMeters = 50;

  /// 默认搜索半径（米）
  static const int defaultSearchRadiusMeters = 30000;

  /// POI 类型码（高德 v3 分类码，用 | 分隔）。
  /// 实测校准结果：
  ///   110000 风景名胜（含旅游景点、部分露营地）
  ///   110100 公园广场
  ///   110200 风景名胜相关
  ///   080504 体育休闲服务/休闲场所/露营地  ← 露营地主类别
  ///   150900 交通设施服务/停车场（150904 公共、150905 专用）
  /// 注意：180000 是「道路附属设施」，实测返回的是高架事故处理点，与本 App 无关。
  static const String poiTypes =
      '110000|110100|110200|080504|150900';

  /// 分组查询用：停车场密度远高于景点，混在一次查询里按距离排序，
  /// 结果会被停车场占满，景点和露营地永远轮不到。因此分三组并发查询再合并。
  static const String poiTypesSights = '110000|110100|110200';
  static const String poiTypesCamps = '080504';
  static const String poiTypesParking = '150900';

  /// 每类 POI 单次拉取条数（高德 offset 上限 25）
  static const int poiPageSize = 10;

  static bool get hasIosKey => AmapKeys.isConfigured(iosKey);
  static bool get hasAndroidKey => AmapKeys.isConfigured(androidKey);

  /// 当前平台的地图 Key 是否可用。
  /// 必须按平台分别判断：iOS 上填了 Android Key 一样白屏，不能算「已配置」。
  static bool get isMapKeyConfigured {
    try {
      return Platform.isIOS ? hasIosKey : hasAndroidKey;
    } catch (_) {
      // 测试环境等无法判定平台的场景，退化为「任一可用」
      return hasIosKey || hasAndroidKey;
    }
  }

  static bool get isWebKeyConfigured => AmapKeys.isConfigured(webServiceKey);
}
