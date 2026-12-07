import 'dart:math';

import '../models/models.dart';

enum ReviewFilter { all, verified, withPhoto, latest }

/// 评价规则：只有持打卡凭证的用户能写评价；赞 / 踩互斥且可撤回；
/// 踩数触阈值后自动隐藏（判定在 Review.isHidden）。
class ReviewService {
  const ReviewService();

  bool canReview(Spot spot, Map<String, CheckinProof> proofs) =>
      proofs.containsKey(spot.id);

  Review addReview({
    required Spot spot,
    required CheckinProof proof,
    required int stars,
    required String text,
    List<String> photos = const <String>[],
  }) {
    final review = Review(
      id: '${spot.id}-mine-${DateTime.now().millisecondsSinceEpoch}',
      user: '我',
      colorValue: 0xFF276B4F,
      text: text.trim(),
      dateLabel: '刚刚',
      stars: stars,
      verified: true,
      photos: photos,
      mine: true,
    );
    spot.reviews = <Review>[review, ...spot.reviews];
    // 新评价计入平均分，进而影响后续的高分优先推荐权重
    final count = spot.ratingCount;
    final next = (spot.rating * count + stars) / (count + 1);
    spot.rating = (next * 10).roundToDouble() / 10;
    spot.ratingCount = count + 1;
    return review;
  }

  /// active=true 表示这次点击是撤回；返回「是否刚刚触发了自动隐藏」。
  bool vote({
    required Review review,
    required bool down,
    required bool active,
  }) {
    final wasHidden = review.isHidden;
    if (active) {
      if (down) {
        review.dislikes = max(0, review.dislikes - 1);
      } else {
        review.likes = max(0, review.likes - 1);
      }
    } else {
      if (down) {
        review.dislikes += 1;
      } else {
        review.likes += 1;
      }
    }
    return !wasHidden && review.isHidden;
  }

  List<Review> filter(List<Review> all, ReviewFilter f) {
    switch (f) {
      case ReviewFilter.verified:
        return all.where((r) => r.verified).toList();
      case ReviewFilter.withPhoto:
        return all.where((r) => r.photos.isNotEmpty).toList();
      case ReviewFilter.latest:
        return all
            .where((r) =>
                r.mine ||
                r.dateLabel == '昨天' ||
                r.dateLabel == '2 天前')
            .toList();
      case ReviewFilter.all:
        return all;
    }
  }
}
