import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/amap_config.dart';
import '../models/models.dart';

/// 服务端返回的打卡判定。客户端不参与最终判定，只展示结果。
class CheckinVerdict {
  final bool approved;
  final String reason;
  final String? proofCode;
  final double? serverDistance;

  const CheckinVerdict({
    required this.approved,
    required this.reason,
    this.proofCode,
    this.serverDistance,
  });
}

abstract class CheckinApi {
  Future<CheckinVerdict> submit({
    required Spot spot,
    required LocationFix fix,
    required double clientDistance,
  });
}

/// 生产实现：把高德定位原始结果上报自有服务端。
///
/// 服务端必须独立完成：
/// 1. 用 POI 坐标与上报坐标重新计算 Haversine 距离，落入 200 m 围栏才通过；
/// 2. 拒绝模拟位置 / 开发者模拟坐标，校验定位精度、移动速度与时间戳新鲜度；
/// 3. 同一账号 + 同一 POI 每日仅发一次凭证，凭证绑定账号并作为评价的唯一依据。
/// 客户端传来的 distance、时间戳一律不可信，仅作排查用。
class HttpCheckinApi implements CheckinApi {
  HttpCheckinApi({
    required this.baseUrl,
    required this.tokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final String Function() tokenProvider;
  final http.Client _client;

  @override
  Future<CheckinVerdict> submit({
    required Spot spot,
    required LocationFix fix,
    required double clientDistance,
  }) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/checkins'),
      headers: <String, String>{
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${tokenProvider()}',
      },
      body: json.encode(<String, dynamic>{
        'spotId': spot.id,
        'poiLatitude': spot.latitude,
        'poiLongitude': spot.longitude,
        'clientDistance': clientDistance,
        'location': fix.toJson(),
      }),
    ).timeout(const Duration(seconds: 10));

    if (response.statusCode != 200) {
      return const CheckinVerdict(
        approved: false,
        reason: '核验服务暂时不可用，请稍后重试',
      );
    }
    final body = json.decode(utf8.decode(response.bodyBytes))
        as Map<String, dynamic>;
    return CheckinVerdict(
      approved: body['approved'] == true,
      reason: body['reason']?.toString() ?? '位置校验未通过',
      proofCode: body['proofCode']?.toString(),
      serverDistance: (body['distance'] as num?)?.toDouble(),
    );
  }
}

/// 本地演示实现：同样严格按真实定位距离判定。
/// 「模拟到达」只在 debug 构建可用，release 包里没有这个后门。
class DemoCheckinApi implements CheckinApi {
  bool simulateArrival = false;
  bool get canSimulate => kDebugMode;

  @override
  Future<CheckinVerdict> submit({
    required Spot spot,
    required LocationFix fix,
    required double clientDistance,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 520));
    final effective =
        (canSimulate && simulateArrival) ? 42.0 : clientDistance;
    final approved = effective <= AmapConfig.checkinFenceMeters;
    return CheckinVerdict(
      approved: approved,
      reason: approved
          ? '位置已核验'
          : '当前位置距景点 ${_format(effective)}，超出 200 m 围栏，打卡未通过',
      proofCode: approved
          ? DateTime.now().millisecondsSinceEpoch.toString().substring(7)
          : null,
      serverDistance: effective,
    );
  }

  String _format(double meters) => meters >= 1000
      ? '${(meters / 1000).toStringAsFixed(2)} km'
      : '${meters.round()} m';
}

class CheckinService {
  const CheckinService({required this.api});

  final CheckinApi api;

  Future<CheckinResult> verifyAndCheckin({
    required Spot spot,
    required LocationFix? fix,
    required bool alreadyChecked,
  }) async {
    if (alreadyChecked) {
      return const CheckinResult(
        success: false,
        message: '这个点位已经打过卡了，去写评价吧',
      );
    }
    if (fix == null) {
      return const CheckinResult(
        success: false,
        message: '尚未获取到真实定位，请先授权定位权限',
      );
    }

    final distance = haversineMeters(
      fix.latitude,
      fix.longitude,
      spot.latitude,
      spot.longitude,
    );

    // 客户端仅做明显的异常拦截，最终通过与否完全以服务端 verdict 为准。
    if (fix.coarseLike) {
      return CheckinResult(
        success: false,
        message: '定位精度不足或疑似模拟位置，无法打卡',
        distanceMeters: distance,
      );
    }
    if (fix.accuracy > AmapConfig.maxAcceptableAccuracyMeters) {
      return CheckinResult(
        success: false,
        message: '定位精度 ±${fix.accuracy.round()} m，需优于 50 m 才能打卡',
        distanceMeters: distance,
      );
    }

    final verdict = await api.submit(
      spot: spot,
      fix: fix,
      clientDistance: distance,
    );
    final serverDistance = verdict.serverDistance ?? distance;
    if (!verdict.approved) {
      return CheckinResult(
        success: false,
        message: verdict.reason,
        distanceMeters: serverDistance,
      );
    }

    final proof = CheckinProof(
      spotId: spot.id,
      code: verdict.proofCode ??
          DateTime.now().millisecondsSinceEpoch.toString().substring(7),
      createdAt: DateTime.now(),
      deviationMeters: serverDistance,
    );
    return CheckinResult(
      success: true,
      message: '打卡成功 · 定位已核验',
      distanceMeters: serverDistance,
      proof: proof,
      serverVerified: true,
    );
  }
}
