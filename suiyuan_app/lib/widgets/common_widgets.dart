import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/models.dart';
import '../state/app_state.dart';

/// 五星评分展示（支持半星精度）
class StarRating extends StatelessWidget {
  const StarRating({
    super.key,
    required this.value,
    this.size = 14,
    this.activeColor = AppColors.gold,
    this.emptyColor = const Color(0xFFDCE3DA),
  });

  final double value;
  final double size;
  final Color activeColor;
  final Color emptyColor;

  Widget _row(Color color) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List<Widget>.generate(
          5,
          (int i) => Padding(
            padding: EdgeInsets.only(right: i == 4 ? 0 : 2),
            child: Icon(Icons.star, size: size, color: color),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: size,
      child: Stack(
        children: <Widget>[
          _row(emptyColor),
          ClipRect(
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: (value / 5).clamp(0.0, 1.0).toDouble(),
              child: _row(activeColor),
            ),
          ),
        ],
      ),
    );
  }
}

/// 写评价时的五星点选
class StarPicker extends StatelessWidget {
  const StarPicker({super.key, required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List<Widget>.generate(5, (int i) {
        final star = i + 1;
        return GestureDetector(
          onTap: () => onChanged(star),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Icon(
              star <= value ? Icons.star : Icons.star_border,
              size: 36,
              color: star <= value ? AppColors.gold : const Color(0xFFDCE3DA),
            ),
          ),
        );
      }),
    );
  }
}

class TagBadge extends StatelessWidget {
  const TagBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.fontSize = 10.5,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.13),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 3),
          ],
          Text(label,
              style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w700,
                  color: color)),
        ],
      ),
    );
  }
}

List<Widget> spotBadges(Spot s) => <Widget>[
      TagBadge(label: s.type.label, color: Color(s.type.colorValue)),
      TagBadge(
        label: s.costBadge,
        color: s.free ? AppColors.green2 : AppColors.orange,
        icon: s.free ? Icons.check : Icons.confirmation_number_outlined,
      ),
      if (s.overnight == true)
        const TagBadge(
            label: '可过夜', color: AppColors.green2, icon: Icons.nightlight_round),
      if (s.overnight == false)
        const TagBadge(label: '不可过夜', color: AppColors.orange),
    ];

/// 统一图片组件：本地实拍图 / 高德 POI 网络图
class SpotImage extends StatelessWidget {
  const SpotImage({
    super.key,
    required this.spot,
    this.height,
    this.width,
    this.radius = 12,
  });

  final Spot spot;
  final double? height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final Widget child = spot.imageIsAsset
        ? Image.asset(spot.image,
            height: height, width: width, fit: BoxFit.cover)
        : CachedNetworkImage(
            imageUrl: spot.image,
            height: height,
            width: width,
            fit: BoxFit.cover,
            placeholder: (BuildContext context, String url) => Container(
              height: height,
              width: width,
              color: const Color(0xFFDCE9DE),
              child: const Center(
                  child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            errorWidget: (BuildContext context, String url, Object error) =>
                Container(
              height: height,
              width: width,
              color: const Color(0xFFDCE9DE),
              child: const Icon(Icons.image_outlined, color: AppColors.faint),
            ),
          );
    return ClipRRect(
        borderRadius: BorderRadius.circular(radius), child: child);
  }
}

/// 实拍图上的角标
class PhotoFrame extends StatelessWidget {
  const PhotoFrame({
    super.key,
    required this.spot,
    required this.height,
    this.label = '实拍',
    this.overlay,
  });

  final Spot spot;
  final double height;
  final String label;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        children: <Widget>[
          Positioned.fill(child: SpotImage(spot: spot, height: height, radius: 0)),
          Positioned(
            right: 10,
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha:0.55),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(label,
                  style: const TextStyle(fontSize: 9.5, color: Colors.white)),
            ),
          ),
          if (overlay != null) overlay!,
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Text(title,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink)),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 7, bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.green : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected ? AppColors.green : AppColors.line),
        ),
        child: Text(label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
              color: selected ? Colors.white : const Color(0xFF5C6C61),
            )),
      ),
    );
  }
}

/// 抽签半径选择：1km / 2km / 5km / 10km / 不限。
///
/// 抽签页与设置页共用同一个组件，避免两处档位不一致（旧设置页是一个
/// 5~30km 的滑块，和抽签页的档位互相对不上）。
class RadiusChips extends StatelessWidget {
  const RadiusChips({
    super.key,
    required this.value,
    required this.onChanged,
    this.showLabel = true,
  });

  /// 当前半径（km），null = 不限。
  final double? value;
  final ValueChanged<double?> onChanged;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    bool selected(double? preset) {
      if (preset == null) return value == null;
      return value != null && (value! - preset).abs() < 0.001;
    }

    return Row(
      children: <Widget>[
        if (showLabel)
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Row(
              children: <Widget>[
                Icon(Icons.radar, size: 13, color: AppColors.sub),
                SizedBox(width: 3),
                Text('半径',
                    style: TextStyle(fontSize: 11, color: AppColors.sub)),
              ],
            ),
          ),
        for (final double? preset in FilterOptions.radiusPresets)
          AppChip(
            label: preset == null ? '不限' : '${preset.round()}km 内',
            selected: selected(preset),
            onTap: () => onChanged(preset),
          ),
      ],
    );
  }
}

class EmptyHint extends StatelessWidget {
  const EmptyHint(this.title, {super.key, this.subtitle, this.icon});

  final String title;
  final String? subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD5E0D5), style: BorderStyle.solid),
        color: Colors.white.withValues(alpha:0.5),
      ),
      child: Column(
        children: <Widget>[
          Icon(icon ?? Icons.explore_outlined, size: 30, color: const Color(0xFFB9C9BD)),
          const SizedBox(height: 10),
          Text(title,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.sub)),
          if (subtitle != null) ...<Widget>[
            const SizedBox(height: 5),
            Text(subtitle!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: AppColors.faint)),
          ],
        ],
      ),
    );
  }
}

/// 紧凑车位条（抽卡卡片 / 列表卡片）
class ParkingStrip extends StatelessWidget {
  const ParkingStrip({super.key, required this.spot});

  final Spot spot;

  @override
  Widget build(BuildContext context) {
    final p = spot.parking;
    if (p == null) return const SizedBox.shrink();
    final full = p.isFull;
    final color = full ? AppColors.red : AppColors.green;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: full ? AppColors.redLight : AppColors.greenLight,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.local_parking, size: 19, color: color),
          const SizedBox(width: 8),
          Text('${p.available}',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: color)),
          Text(' / ${p.total}',
              style: const TextStyle(fontSize: 11, color: AppColors.sub)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(full ? '当前已满位' : '可用车位\n${p.updatedLabel}',
                style: const TextStyle(fontSize: 10, color: AppColors.sub, height: 1.4)),
          ),
          SizedBox(
            width: 52,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: p.ratio,
                minHeight: 5,
                backgroundColor: color.withValues(alpha:0.16),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 列表 / 地图底部用的去处卡片
class SpotCard extends StatelessWidget {
  const SpotCard({
    super.key,
    required this.spot,
    required this.onTap,
    this.showChecked = true,
  });

  final Spot spot;
  final VoidCallback onTap;
  final bool showChecked;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: AppTheme.cardDecoration,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SpotImage(spot: spot, height: 90, width: 90),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(spot.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700)),
                      ),
                      if (showChecked && state.isChecked(spot.id))
                        const TagBadge(
                            label: '已打卡',
                            color: AppColors.green2,
                            icon: Icons.check,
                            fontSize: 9),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: <Widget>[
                      StarRating(value: spot.rating, size: 12),
                      const SizedBox(width: 5),
                      Text(spot.rating.toStringAsFixed(1),
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.gold)),
                      const SizedBox(width: 4),
                      Text('(${spot.ratingCount})',
                          style: const TextStyle(
                              fontSize: 9.5, color: AppColors.faint)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text('${spot.distanceLabel} · 驾车约 ${spot.driveMinutes} 分钟',
                      style: const TextStyle(
                          fontSize: 10.5, color: AppColors.sub)),
                  const SizedBox(height: 7),
                  Wrap(spacing: 5, runSpacing: 4, children: spotBadges(spot)),
                  if (spot.parking != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Row(
                        children: <Widget>[
                          Icon(Icons.local_parking,
                              size: 13,
                              color: spot.parking!.isFull
                                  ? AppColors.red
                                  : AppColors.green2),
                          const SizedBox(width: 4),
                          Text(
                            spot.parking!.isFull
                                ? '当前已满位'
                                : '可用车位 ${spot.parking!.available} / ${spot.parking!.total}',
                            style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: spot.parking!.isFull
                                    ? AppColors.red
                                    : AppColors.green2),
                          ),
                        ],
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Text(spot.free ? '无需门票' : spot.priceLabel,
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: spot.free
                                  ? AppColors.green2
                                  : AppColors.orange)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 抽卡结果大卡（含盲盒遮罩）
class DrawResultCard extends StatelessWidget {
  const DrawResultCard({
    super.key,
    required this.spot,
    required this.blurred,
    required this.highRatedFirst,
    required this.onTap,
  });

  final Spot spot;
  final bool blurred;
  final bool highRatedFirst;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: AppTheme.cardDecoration,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                PhotoFrame(
                  spot: spot,
                  height: 150,
                  overlay: Positioned(
                    left: 12,
                    top: 12,
                    child: Row(children: spotBadges(spot)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(15),
                  child: ImageFiltered(
                    enabled: blurred,
                    // 轻度高斯模糊，营造盲盒效果
                    imageFilter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(spot.name,
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800)),
                            ),
                            StarRating(value: spot.rating, size: 13),
                            const SizedBox(width: 5),
                            Text(spot.rating.toStringAsFixed(1),
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.gold)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                            '${spot.distanceLabel} · 驾车约 ${spot.driveMinutes} 分钟 · ${spot.openTime}',
                            style: const TextStyle(
                                fontSize: 11, color: AppColors.sub)),
                        const SizedBox(height: 9),
                        Text(spot.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12, height: 1.65, color: Color(0xFF5B6B60))),
                        ParkingStrip(spot: spot),
                        const SizedBox(height: 11),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            highRatedFirst
                                ? const TagBadge(
                                    label: '高分优先',
                                    color: AppColors.orange,
                                    icon: Icons.star)
                                : const Text('缘分已到',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.orange,
                                        fontWeight: FontWeight.w700)),
                            const Row(
                              children: <Widget>[
                                Text('看看详情',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.green)),
                                Icon(Icons.arrow_forward,
                                    size: 14, color: AppColors.green),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (blurred)
              Positioned.fill(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(Icons.auto_awesome,
                          size: 30, color: AppColors.green),
                      const SizedBox(height: 9),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 9),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text('点击揭晓这份缘分',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 游客评价条目：含五星、实拍配图、点赞 / 拉踩、自动隐藏折叠
class ReviewTile extends StatelessWidget {
  const ReviewTile({
    super.key,
    required this.review,
    required this.onPhotoTap,
  });

  final Review review;
  final ValueChanged<String> onPhotoTap;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final hidden = review.isHidden && !state.isRevealed(review.id);

    if (hidden) {
      return Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F6F2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFD6DFD4)),
        ),
        child: Row(
          children: <Widget>[
            const Icon(Icons.info_outline, size: 17, color: AppColors.faint),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('这条评价已被折叠',
                      style: TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(
                      '${review.dislikes} 位用户反馈内容与实际情况不符，已对所有用户隐藏',
                      style: const TextStyle(
                          fontSize: 10, color: AppColors.sub, height: 1.5)),
                ],
              ),
            ),
            GestureDetector(
              onTap: () => state.revealReview(review.id),
              child: const Text('仍要查看 ›',
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.green)),
            ),
          ],
        ),
      );
    }

    final liked = state.likedReviews.contains(review.id);
    final disliked = state.dislikedReviews.contains(review.id);
    final folded = review.isHidden;

    return Container(
      padding: const EdgeInsets.only(top: 13, bottom: 4),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              CircleAvatar(
                radius: 16,
                backgroundColor: Color(review.colorValue),
                child: Text(review.user.substring(0, 1),
                    style: const TextStyle(fontSize: 12, color: Colors.white)),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(review.user,
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700)),
                        if (review.mine)
                          const TagBadge(label: '我的评价', color: AppColors.orange),
                        if (review.verified)
                          const TagBadge(
                              label: '已打卡认证',
                              color: AppColors.green2,
                              icon: Icons.check,
                              fontSize: 9),
                        if (folded)
                          const TagBadge(
                              label: '已被折叠', color: AppColors.red, fontSize: 9),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text('${review.dateLabel} · 来自随缘旅行用户',
                        style: const TextStyle(
                            fontSize: 9.5, color: AppColors.faint)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              StarRating(value: review.stars.toDouble(), size: 12),
              const SizedBox(width: 6),
              Text('${review.stars}.0',
                  style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.gold)),
            ],
          ),
          const SizedBox(height: 6),
          Text(review.text,
              style: const TextStyle(
                  fontSize: 11.5, height: 1.7, color: Color(0xFF4E6055))),
          if (review.photos.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: review.photos
                    .map((String p) => GestureDetector(
                          onTap: () => onPhotoTap(p),
                          child: Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: p.startsWith('http')
                                  ? CachedNetworkImage(
                                      imageUrl: p,
                                      height: 62,
                                      width: 62,
                                      fit: BoxFit.cover)
                                  : Image.asset(p,
                                      height: 62, width: 62, fit: BoxFit.cover),
                            ),
                          ),
                        ))
                    .toList(),
              ),
            ),
          const SizedBox(height: 9),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                  folded
                      ? '仅主动展开时可见'
                      : review.verified
                          ? '评价基于真实到访'
                          : '未核验到访',
                  style: const TextStyle(fontSize: 9.5, color: AppColors.faint)),
              Row(
                children: <Widget>[
                  _VoteButton(
                    icon: Icons.thumb_up_outlined,
                    count: review.likes,
                    active: liked,
                    color: AppColors.green2,
                    onTap: () => _vote(context, state, false),
                  ),
                  const SizedBox(width: 6),
                  _VoteButton(
                    icon: Icons.thumb_down_outlined,
                    count: review.dislikes,
                    active: disliked,
                    color: AppColors.red,
                    onTap: () => _vote(context, state, true),
                  ),
                ],
              ),
            ],
          ),
          if (folded)
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: () => state.foldReview(review.id),
                child: const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('重新收起',
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.green)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _vote(BuildContext context, AppState state, bool down) async {
    final becameHidden = await state.voteReview(review, down: down);
    if (!context.mounted) return;
    if (becameHidden) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('多人反馈不实，这条评价已自动隐藏'),
        duration: Duration(seconds: 2),
      ));
    }
  }
}

class _VoteButton extends StatelessWidget {
  const _VoteButton({
    required this.icon,
    required this.count,
    required this.active,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final int count;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha:0.12) : const Color(0xFFF5F8F3),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 12, color: active ? color : AppColors.sub),
            const SizedBox(width: 4),
            Text('$count',
                style: TextStyle(
                    fontSize: 10,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                    color: active ? color : AppColors.sub)),
          ],
        ),
      ),
    );
  }
}
