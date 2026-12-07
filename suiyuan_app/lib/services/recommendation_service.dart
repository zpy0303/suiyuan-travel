import 'dart:math';

import '../models/models.dart';

/// 随缘推荐：先按条件收窄候选池，再做加权随机。
///
/// 评分优先是核心：评分越高的景点权重按 (rating - 3.2)^2 放大，
/// 4.9 分被抽中的机会约为 4.0 分的 4 倍；仍保留随机性，不会变成纯排行榜。
class RecommendationService {
  const RecommendationService();

  List<Spot> applyFilter(List<Spot> pool, FilterOptions f) {
    return pool.where((s) {
      if (f.type != null && s.type != f.type) {
        return false;
      }
      if (f.cost == CostMode.freeOnly && !s.free) {
        return false;
      }
      if (f.cost == CostMode.paidOnly && s.free) {
        return false;
      }
      // 半径为 null 表示不限范围，此时不做距离剔除
      if (f.maxDistanceKm != null &&
          s.distanceMeters != null &&
          s.distanceMeters! / 1000 > f.maxDistanceKm!) {
        return false;
      }
      if (f.parkingOnly && (s.parking == null || s.parking!.isFull)) {
        return false;
      }
      if (f.hideFull && s.parking != null && s.parking!.isFull) {
        return false;
      }
      return true;
    }).toList();
  }

  List<Spot> applySort(List<Spot> input, SortMode mode) {
    final list = List<Spot>.of(input);
    switch (mode) {
      case SortMode.rating:
        list.sort((a, b) {
          final byRating = b.rating.compareTo(a.rating);
          if (byRating != 0) return byRating;
          return (a.distanceMeters ?? 0).compareTo(b.distanceMeters ?? 0);
        });
        break;
      case SortMode.distance:
        list.sort((a, b) =>
            (a.distanceMeters ?? 0).compareTo(b.distanceMeters ?? 0));
        break;
      case SortMode.random:
        list.sort((a, b) => a.id.hashCode.compareTo(b.id.hashCode));
        break;
    }
    return list;
  }

  /// 返回本次抽中的去处；池子为空时返回 null。
  Spot? draw({
    required List<Spot> pool,
    required FilterOptions filter,
    String? lastId,
    bool highRatedFirst = true,
    bool freeFirst = false,
    Random? random,
  }) {
    var candidates = applyFilter(pool, filter);
    if (candidates.isEmpty) return null;
    if (candidates.length > 1 && lastId != null) {
      final reduced =
          candidates.where((s) => s.id != lastId).toList(growable: false);
      if (reduced.isNotEmpty) candidates = reduced;
    }

    final rnd = random ?? Random();
    final weights = candidates
        .map((s) => weightFor(
              s,
              filter,
              highRatedFirst: highRatedFirst,
              freeFirst: freeFirst,
            ))
        .toList();
    final total = weights.fold<double>(0, (sum, w) => sum + w);
    var ticket = rnd.nextDouble() * total;
    for (var i = 0; i < candidates.length; i++) {
      ticket -= weights[i];
      if (ticket <= 0) return candidates[i];
    }
    return candidates.last;
  }

  double weightFor(
    Spot s,
    FilterOptions f, {
    required bool highRatedFirst,
    required bool freeFirst,
  }) {
    // 距离衰减：以当前抽签半径归一化。
    // 选 1km 时池子里全是 1km 内的点，必须按 1km 归一化才有区分度；
    // 不限范围时用 50km 作基准，避免远处点位被一刀切压到最低权重。
    final ref = max(1.0, f.effectiveMaxKm);
    final nearRatio = ((ref - s.distanceKm) / ref).clamp(0.0, 1.0);
    var w = 0.55 + 1.45 * nearRatio;
    if (highRatedFirst) {
      w *= max(0.25, pow(s.rating - 3.2, 2) * 1.4);
    }
    if (freeFirst && s.free) w *= 2.1;
    if (s.parking != null && s.parking!.isFull) w *= 0.4;
    return w.toDouble();
  }

  /// 5★ ~ 1★ 的占比，用于详情页评分分布条（合计 100）。
  List<int> ratingDistribution(double rating) {
    final five = ((rating - 3.5) / 1.5 * 74 + 20).round().clamp(34, 88).toInt();
    final four = ((100 - five) * 0.62).round();
    final three = ((100 - five) * 0.24).round();
    final two = max(1, ((100 - five) * 0.09).round());
    final one = max(0, 100 - five - four - three - two);
    return <int>[five, four, three, two, one];
  }
}
