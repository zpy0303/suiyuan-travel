import { cfg } from './config.js';

/** Haversine 球面距离，单位米 */
export function haversineMeters(lat1, lon1, lat2, lon2) {
  const r = 6371008.8;
  const rad = (d) => (d * Math.PI) / 180;
  const p1 = rad(lat1);
  const p2 = rad(lat2);
  const dp = rad(lat2 - lat1);
  const dl = rad(lon2 - lon1);
  const a =
    Math.sin(dp / 2) ** 2 +
    Math.cos(p1) * Math.cos(p2) * Math.sin(dl / 2) ** 2;
  return 2 * r * Math.asin(Math.sqrt(a));
}

/**
 * 服务端打卡校验。客户端传来的距离、时间戳一律不采信。
 * 返回 { approved, distance, reason, flags }
 */
export function evaluateCheckin({ spot, location, lastCheckin, now = Date.now() }) {
  const flags = [];
  const lat = Number(location?.latitude);
  const lng = Number(location?.longitude);
  const accuracy = Number(location?.accuracy ?? 9999);

  if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
    return { approved: false, distance: null, reason: '缺少有效经纬度', flags: ['bad_coordinate'] };
  }

  const distance = haversineMeters(lat, lng, Number(spot.latitude), Number(spot.longitude));

  // 1. 定位精度
  if (!Number.isFinite(accuracy) || accuracy > cfg.maxAccuracyMeters) {
    flags.push('poor_accuracy');
  }
  // 2. 基站 / WiFi 等低精度定位类型，不足以证明本人到场
  if (location?.coarseLike === true) flags.push('coarse_location');
  if (['2', '4', '5', '6', '8'].includes(String(location?.locationType ?? ''))) {
    flags.push('low_accuracy_type');
  }
  // 3. 定位结果是否过期（防录制回放）
  const locationTs = Date.parse(location?.locationTime ?? '');
  if (Number.isFinite(locationTs)) {
    const ageSeconds = (now - locationTs) / 1000;
    if (ageSeconds > cfg.maxLocationAgeSeconds || ageSeconds < -60) {
      flags.push('stale_timestamp');
    }
  }
  // 4. 速度合理性：与上一次打卡位置比较，超过阈值视为瞬移
  if (lastCheckin) {
    const moved = haversineMeters(
      lat, lng,
      Number(lastCheckin.latitude), Number(lastCheckin.longitude),
    );
    const hours = (now - new Date(lastCheckin.created_at).getTime()) / 3600000;
    if (hours > 0 && moved / 1000 / hours > cfg.maxSpeedKmh) {
      flags.push('impossible_speed');
    }
  }
  // 5. 电子围栏
  if (distance > cfg.fenceMeters) {
    flags.push('outside_fence');
  }

  const approved = flags.length === 0;
  const reason = approved
    ? '位置已核验'
    : distance > cfg.fenceMeters
      ? `距景点 ${formatMeters(distance)}，超出 ${cfg.fenceMeters} m 围栏`
      : `定位校验未通过：${flags.join(', ')}`;
  return { approved, distance: Math.round(distance * 10) / 10, reason, flags };
}

export function formatMeters(m) {
  return m >= 1000 ? `${(m / 1000).toFixed(2)} km` : `${Math.round(m)} m`;
}

/** 评价自动隐藏判定（与 Flutter 端 ReviewPolicy 保持一致） */
export function shouldHideReview(likes, dislikes) {
  return dislikes >= cfg.hideDislikes && dislikes >= likes * cfg.hideRatio;
}
