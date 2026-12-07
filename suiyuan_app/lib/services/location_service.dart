import 'dart:async';
import 'dart:convert';

import 'package:amap_flutter_location/amap_flutter_location.dart';
import 'package:amap_flutter_location/amap_location_option.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';

import '../config/amap_config.dart';
import '../models/models.dart';
import '../utils/coord_transform.dart';

/// 定位通道。
///
/// [amap]   —— 高德定位 SDK，需要有效的 iOS / Android Key，能直接给出地址与 POI 语义。
/// [native] —— 系统定位（iOS CoreLocation / Android FusedLocation），不需要任何 Key，
///             但返回 WGS-84，必须经 CoordTransform 纠偏成 GCJ-02 才能和高德地图对齐。
enum LocationChannel {
  amap('高德定位'),
  native('系统定位');

  const LocationChannel(this.label);
  final String label;
}

/// 定位服务：双通道，保证「没有高德 Key 也能定位」。
///
/// 为什么要有 native 兜底：
///   高德定位 SDK 的 Key 一旦无效（占位符 / 未绑定 Bundle ID / 未过审），
///   `startLocation()` 不会报错，而是**静默不回调**，UI 就永远停在「定位中」。
///   系统定位不依赖任何第三方 Key，是更可靠的第一优先级通道。
///
/// 本类对外只暴露一种坐标：**GCJ-02**。
///   地图、距离、打卡围栏全部按 GCJ-02 计算，调用方无需区分通道。
class LocationService {
  LocationService();

  final AMapFlutterLocation _plugin = AMapFlutterLocation();
  final StreamController<LocationFix> _controller =
      StreamController<LocationFix>.broadcast();
  final StreamController<String> _errors = StreamController<String>.broadcast();

  StreamSubscription<dynamic>? _amapSub;
  StreamSubscription<Position>? _nativeSub;
  Timer? _timeout;

  LocationFix? latest;
  LocationChannel channel = LocationChannel.native;

  /// 最近一次定位错误的可读文案（同步可读，方便 UI 立即展示）。
  String? lastError;

  bool _started = false;
  bool _initialized = false;
  bool _addressLookupStarted = false;
  bool _accuracyWarned = false;

  Stream<LocationFix> get stream => _controller.stream;
  Stream<String> get errors => _errors.stream;
  bool get hasFix => latest != null;
  bool get usingAmap => channel == LocationChannel.amap;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    // 定位默认走系统定位：不依赖任何 Key，不会因为高德 Key 平台不匹配而静默失败。
    // 只有显式打开 AmapConfig.useAmapLocation 且当前平台 Key 有效时才走高德。
    final bool useAmap =
        AmapConfig.useAmapLocation && AmapConfig.isMapKeyConfigured;
    channel = useAmap ? LocationChannel.amap : LocationChannel.native;
    if (channel == LocationChannel.native) return;

    // —— 隐私合规（正式版应传入真实的用户同意结果）——
    AMapFlutterLocation.updatePrivacyShow(true, true);
    AMapFlutterLocation.updatePrivacyAgree(true);

    AMapFlutterLocation.setApiKey(AmapConfig.androidKey, AmapConfig.iosKey);

    final option = AMapLocationOption()
      ..needAddress = true
      ..geoLanguage = GeoLanguage.ZH
      ..onceLocation = false
      ..locationMode = AMapLocationMode.Hight_Accuracy
      ..desiredAccuracy = DesiredAccuracy.Best
      ..locationInterval = 3000
      ..distanceFilter = 10.0
      // 对应 ios/Runner/Info.plist 中 NSLocationTemporaryUsageDescriptionDictionary 的 key。
      // iOS 14+ 用户只给了「模糊定位」时，打卡前可用它临时申请精确定位。
      ..fullAccuracyPurposeKey = 'FullAccuracyForCheckin';
    _plugin.setLocationOption(option);

    _amapSub = _plugin.onLocationChanged().listen((event) {
      final map = Map<String, dynamic>.from(event as Map);
      final code = map['errorCode']?.toString() ?? '';
      if (code.isNotEmpty && code != '0') {
        _emitError(_amapErrorText(code, map['errorInfo']?.toString()));
        return;
      }
      final fix = _parse(map);
      if (fix == null) {
        _emitError('定位返回数据不完整，请重试');
        return;
      }
      _timeout?.cancel();
      lastError = null;
      latest = fix;
      _controller.add(fix);
      _lookupAddress(fix.latitude, fix.longitude);
    });
  }

  /// 申请「使用期间」定位权限；被永久拒绝时引导到系统设置。
  Future<bool> ensurePermission() async {
    var serviceEnabled = true;
    try {
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      // 个别平台不支持查询，交给后续 getCurrentPosition 判定
    }
    if (!serviceEnabled) {
      _emitError('手机定位服务未开启：设置 → 隐私与安全性 → 定位服务');
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.deniedForever) {
      _emitError('定位权限被永久拒绝：设置 → 随缘旅行 → 位置 → 使用App时');
      await openAppSettings();
      return false;
    }
    if (permission == LocationPermission.denied) {
      _emitError('未授予定位权限，无法推荐附近景点');
      return false;
    }
    return true;
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    lastError = null;

    if (channel == LocationChannel.amap) {
      _plugin.startLocation();
      _armTimeout();
      return;
    }
    await _startNative();
  }

  Future<void> _startNative() async {
    _armTimeout();

    // 先用一次性定位拿首帧，UI 不必等流的第一条事件。
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 15),
        ),
      );
      _onNativePosition(pos);
    } on TimeoutException {
      _emitError('定位超时：室内或地下车库信号弱，请到窗边、室外重试');
    } on LocationServiceDisabledException {
      _emitError('手机定位服务未开启：设置 → 隐私与安全性 → 定位服务');
    } on PermissionDeniedException {
      _emitError('定位权限被拒绝：设置 → 随缘旅行 → 位置 → 使用App时');
    } catch (e) {
      _emitError('定位失败：$e');
    }

    await _nativeSub?.cancel();
    _nativeSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 5,
      ),
    ).listen(
      _onNativePosition,
      onError: (Object e) => _emitError('定位中断：$e'),
      cancelOnError: false,
    );
  }

  void _onNativePosition(Position p) {
    // 关键一步：CoreLocation / GPS 给的是 WGS-84，必须纠偏成 GCJ-02，
    // 否则地图蓝点会偏移 300~800 米，200 米打卡围栏会全部误判。
    final (lat, lng) = CoordTransform.wgs84ToGcj02(p.latitude, p.longitude);

    final fix = LocationFix(
      latitude: lat,
      longitude: lng,
      accuracy: p.accuracy,
      speed: p.speed,
      address: latest?.address ?? '',
      city: latest?.city ?? '',
      district: latest?.district ?? '',
      locationTime: p.timestamp.toIso8601String(),
      locationType: 'native',
      receivedAt: DateTime.now(),
      coarseLike: p.accuracy > 100,
    );

    _timeout?.cancel();
    lastError = null;
    latest = fix;
    _controller.add(fix);

    _lookupAddress(lat, lng);
    _checkAccuracyMode();
  }

  /// iOS 14+ 可能只给了「大致位置」（约 5 公里误差），打卡围栏无法通过。
  Future<void> _checkAccuracyMode() async {
    if (_accuracyWarned) return;
    try {
      final status = await Geolocator.getLocationAccuracy();
      if (status == LocationAccuracyStatus.reduced) {
        _accuracyWarned = true;
        _emitError('当前为「大致位置」：打卡需精确位置，请到 设置 → 随缘旅行 → 精确位置 打开');
      }
    } catch (_) {
      // 平台不支持时忽略
    }
  }

  /// 逆地理：只有配置了 Web 服务 Key 才调用，把经纬度换成可读地址。
  /// 失败不影响定位本身。
  Future<void> _lookupAddress(double lat, double lng) async {
    if (_addressLookupStarted || !AmapConfig.isWebKeyConfigured) return;
    _addressLookupStarted = true;
    try {
      final uri = Uri.parse(
        'https://restapi.amap.com/v3/geocode/regeo'
        '?key=${AmapConfig.webServiceKey}'
        '&location=${lng.toStringAsFixed(6)},${lat.toStringAsFixed(6)}'
        '&extensions=base',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return;

      final json = jsonDecode(resp.body);
      if (json is! Map) return;
      final regeo = json['regeocode'];
      if (regeo is! Map) return;
      final comp = regeo['addressComponent'];
      final component = comp is Map ? comp : const <String, dynamic>{};

      final current = latest;
      if (current == null) return;

      latest = LocationFix(
        latitude: current.latitude,
        longitude: current.longitude,
        accuracy: current.accuracy,
        speed: current.speed,
        address: regeo['formatted_address']?.toString() ?? '',
        city: _asText(component['city']) ??
            _asText(component['province']) ??
            '',
        district: _asText(component['district']) ?? '',
        locationTime: current.locationTime,
        locationType: current.locationType,
        receivedAt: current.receivedAt,
        coarseLike: current.coarseLike,
      );
      _controller.add(latest!);
    } catch (_) {
      // 逆地理失败（网络抖动 / 配额）时允许下一次定位重试，
      // 否则一次失败就永久没有地址，只能显示坐标。
      _addressLookupStarted = false;
    }
  }

  /// 高德 Key 无效时 SDK 不报错也不回调，只能靠超时兜底提示。
  void _armTimeout() {
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 20), () {
      if (latest != null) return;
      if (channel == LocationChannel.amap) {
        _emitError('高德定位 20 秒无回调：Key 可能未绑定 Bundle ID com.suiyuan.travel 或未通过审核');
      } else {
        _emitError('仍未获取到位置：请确认系统定位服务已开启，并到室外重试');
      }
    });
  }

  String _amapErrorText(String code, String? info) {
    final detail = (info ?? '').isEmpty ? '' : '（$info）';
    switch (code) {
      case '12':
        return '高德定位缺少权限或 Key 校验失败$detail';
      case '13':
        return '高德定位失败，请检查网络或稍后重试$detail';
      case '3':
        return '高德 Key 校验失败：请确认 Key 绑定的 Bundle ID 为 com.suiyuan.travel$detail';
      default:
        return '定位失败（错误码 $code）$detail';
    }
  }

  String? _asText(dynamic v) {
    if (v == null) return null;
    if (v is String) return v.isEmpty ? null : v;
    if (v is List) return v.isEmpty ? null : v.first.toString();
    return v.toString();
  }

  void stop() {
    if (!_started) return;
    _started = false;
    _timeout?.cancel();
    if (channel == LocationChannel.amap) {
      _plugin.stopLocation();
    }
    _nativeSub?.cancel();
    _nativeSub = null;
  }

  LocationFix? _parse(Map<String, dynamic> m) {
    final lat = _asDouble(m['latitude']);
    final lng = _asDouble(m['longitude']);
    if (lat == null || lng == null) return null;

    final accuracy = _asDouble(m['accuracy']) ?? 999;
    final type = m['locationType']?.toString() ?? '';
    // 基站 / WiFi 等低精度定位类型不适合用来证明「人确实到了现场」。
    final coarseType = const ['2', '4', '5', '6', '8'].contains(type);

    return LocationFix(
      latitude: lat,
      longitude: lng,
      accuracy: accuracy,
      speed: _asDouble(m['speed']) ?? 0,
      address: m['address']?.toString() ?? '',
      city: m['city']?.toString() ?? '',
      district: m['district']?.toString() ?? '',
      locationTime: m['locationTime']?.toString() ?? '',
      locationType: type,
      receivedAt: DateTime.now(),
      coarseLike: accuracy > 100 || coarseType,
    );
  }

  double? _asDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  void _emitError(String message) {
    lastError = message;
    if (!_errors.isClosed) _errors.add(message);
  }

  void dispose() {
    _timeout?.cancel();
    _amapSub?.cancel();
    _nativeSub?.cancel();
    if (_started) {
      if (channel == LocationChannel.amap) {
        _plugin.stopLocation();
      }
      _plugin.destroy();
    }
    _controller.close();
    _errors.close();
  }
}
