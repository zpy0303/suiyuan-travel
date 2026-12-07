import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_theme.dart';
import '../models/models.dart';
import '../services/recommendation_service.dart';
import '../services/review_service.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/sheets.dart';

class DetailScreen extends StatelessWidget {
  const DetailScreen({super.key, required this.spotId});

  final String spotId;

  void _openPhoto(BuildContext context, String path) {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => Dialog(
        backgroundColor: Colors.transparent,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: path.startsWith('http')
              ? CachedNetworkImage(imageUrl: path, fit: BoxFit.cover)
              : Image.asset(path, fit: BoxFit.cover),
        ),
      ),
    );
  }

  void _onWriteReview(BuildContext context, AppState state, Spot spot) {
    if (!state.isChecked(spot.id)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('需要先到达景点并通过定位打卡，才能评价'),
        duration: Duration(seconds: 2),
      ));
      showCheckinSheet(context, spot.id);
      return;
    }
    showReviewSheet(context, spot.id);
  }

  Future<void> _navigate(BuildContext context, Spot spot) async {
    final uri = Uri.parse(
      'https://uri.amap.com/navigation?to=${spot.longitude},${spot.latitude},'
      '${Uri.encodeComponent(spot.name)}&mode=car&src=suiyuan&coordinate=gaode&callnative=1',
    );
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('未检测到高德地图，请先安装')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final spot = state.byId(spotId);
    if (spot == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('去处详情')),
        body: const Center(child: Text('这个点位已经不在列表里了')),
      );
    }
    final topPad = MediaQuery.of(context).padding.top;

    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: <Widget>[
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: <Widget>[
                  _hero(context, state, spot, topPad),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _titleCard(state, spot),
                        const SizedBox(height: 12),
                        _metrics(spot),
                        const SizedBox(height: 12),
                        _checkinCard(context, state, spot),
                        const SizedBox(height: 12),
                        _gallery(context, spot),
                        if (spot.parking != null) ...<Widget>[
                          const SizedBox(height: 12),
                          _parkingPanel(context, state, spot),
                        ],
                        const SizedBox(height: 12),
                        _aboutCard(spot),
                        const SizedBox(height: 12),
                        _reviews(context, state, spot),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _bottomBar(context, state, spot),
          ],
        ),
      ),
    );
  }

  Widget _hero(
      BuildContext context, AppState state, Spot spot, double topPad) {
    return SizedBox(
      height: 250,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: PhotoFrame(spot: spot, height: 250, label: '实拍'),
          ),
          Positioned(
            top: topPad + 10,
            left: 14,
            right: 14,
            child: Row(
              children: <Widget>[
                _roundButton(Icons.arrow_back_ios_new,
                    () => Navigator.pop(context)),
                const Spacer(),
                GestureDetector(
                  onTap: () => _openPhoto(context, spot.image),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha:0.58),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Row(
                      children: <Widget>[
                        Icon(Icons.photo_library_outlined,
                            size: 13, color: Colors.white),
                        SizedBox(width: 5),
                        Text('实拍图集 · 3 张',
                            style: TextStyle(
                                fontSize: 10, color: Colors.white)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _roundButton(
                  state.isFavorite(spot.id)
                      ? Icons.favorite
                      : Icons.favorite_border,
                  () => state.toggleFavorite(spot.id),
                  color: state.isFavorite(spot.id) ? AppColors.red : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _roundButton(IconData icon, VoidCallback onTap, {Color? color}) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 17, color: color ?? AppColors.ink),
        ),
      );

  Widget _titleCard(AppState state, Spot spot) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(spot.name,
                    style: const TextStyle(
                        fontSize: 21, fontWeight: FontWeight.w800)),
              ),
              if (state.isChecked(spot.id))
                const TagBadge(
                    label: '已打卡',
                    color: AppColors.green2,
                    icon: Icons.check,
                    fontSize: 9),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              const Icon(Icons.place_outlined,
                  size: 13, color: AppColors.sub),
              const SizedBox(width: 4),
              Expanded(
                child: Text(spot.address,
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.sub)),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Wrap(spacing: 5, runSpacing: 5, children: spotBadges(spot)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: spot.tags
                .map((String t) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F6F1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(t,
                          style: const TextStyle(
                              fontSize: 10.5, color: Color(0xFF698073))),
                    ))
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _metrics(Spot spot) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: AppTheme.cardDecoration,
      child: Row(
        children: <Widget>[
          _Metric(
              value: spot.distanceLabel,
              label: '距你 · 约 ${spot.driveMinutes} 分钟'),
          _Metric(
              value: spot.costBadge,
              label: spot.type == SpotType.sight ? '门票' : '使用费用',
              orange: !spot.free),
          _Metric(
              value: '${spot.rating.toStringAsFixed(1)} ★',
              // 高德真实 POI 带高德评分，但 App 内还没有人评价，不能笼统写「0 条」
              label: spot.ratingCount > 0
                  ? '五星 · ${spot.ratingCount} 条'
                  : '高德综合评分'),
        ],
      ),
    );
  }

  Widget _checkinCard(BuildContext context, AppState state, Spot spot) {
    final proof = state.checkins[spot.id];
    if (proof != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: <Color>[Color(0xFFE7F4EA), Color(0xFFDCEEE2)]),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFD8EBDD)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Row(
              children: <Widget>[
                Icon(Icons.check_circle, size: 19, color: AppColors.green),
                SizedBox(width: 8),
                Text('打卡成功 · 位置已核验',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
                '凭证 CI-${proof.code} · ${proof.timeLabel} 打卡 · 定位偏差 ${proof.deviationMeters.round()} m（围栏 200 m）',
                style: const TextStyle(
                    fontSize: 10.5, height: 1.6, color: AppColors.green)),
            const SizedBox(height: 11),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => showReviewSheet(context, spot.id),
                icon: const Icon(Icons.star_outline, size: 16),
                label: const Text('写一条五星评价'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.green,
                  side: const BorderSide(color: Color(0xFFCFE5D4)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11)),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: <Color>[Color(0xFFEFF8F0), Color(0xFFE5F2E9)]),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD8EBDD)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.green,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.place, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('到达后才能打卡',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                    SizedBox(height: 4),
                    Text(
                        '读取高德实际 GPS 位置与景点坐标比对，必须落在 200 m 围栏内才发打卡凭证。',
                        style: TextStyle(
                            fontSize: 10.5,
                            height: 1.6,
                            color: Color(0xFF64806C))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => showCheckinSheet(context, spot.id),
              icon: const Icon(Icons.gpp_good_outlined, size: 16),
              label: const Text('核验定位并打卡',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.green,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              _MiniTag('POI ${spot.latitude.toStringAsFixed(4)}, ${spot.longitude.toStringAsFixed(4)}'),
              const _MiniTag('围栏 200 m'),
              const _MiniTag('服务端校验'),
              const _MiniTag('拒绝模拟位置'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _gallery(BuildContext context, Spot spot) {
    final labels = <String>['正门附近', '核心景观', '沿途视角'];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SectionTitle('特色实拍',
              trailing: Text('点开看大图',
                  style: TextStyle(fontSize: 10, color: AppColors.faint))),
          const SizedBox(height: 10),
          SizedBox(
            height: 82,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: spot.gallery.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (BuildContext context, int i) {
                final path = spot.gallery[i];
                return GestureDetector(
                  onTap: () => _openPhoto(context, path),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 118,
                      height: 82,
                      child: Stack(
                        children: <Widget>[
                          Positioned.fill(
                            child: path.startsWith('http')
                                ? CachedNetworkImage(
                                    imageUrl: path, fit: BoxFit.cover)
                                : Image.asset(path, fit: BoxFit.cover),
                          ),
                          Positioned(
                            left: 6,
                            bottom: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha:0.55),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(labels[i % labels.length],
                                  style: const TextStyle(
                                      fontSize: 9, color: Colors.white)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          const Text('实地拍摄并审核 · 当前为演示素材',
              style: TextStyle(fontSize: 9.5, color: AppColors.faint)),
        ],
      ),
    );
  }

  Widget _parkingPanel(BuildContext context, AppState state, Spot spot) {
    final p = spot.parking!;
    final full = p.isFull;
    final color = full ? AppColors.red : AppColors.green;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SectionTitle('实时停车位'),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: full ? AppColors.redLight : AppColors.greenLight,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text('${p.available}',
                        style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            color: color)),
                    Text(' / ${p.total}',
                        style: const TextStyle(
                            fontSize: 14, color: AppColors.sub)),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => state.refreshParking(spot),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha:0.85),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Row(
                          children: <Widget>[
                            Icon(Icons.refresh,
                                size: 13, color: AppColors.green),
                            SizedBox(width: 4),
                            Text('刷新',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.green)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                    full ? '当前已满位，建议换一处' : '个车位当前可用 · ${p.updatedLabel}',
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.sub)),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: p.ratio,
                    minHeight: 7,
                    backgroundColor: color.withValues(alpha:0.15),
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
                const SizedBox(height: 7),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text('数据来自场地方 / 用户上报',
                        style: TextStyle(
                            fontSize: 9.5, color: AppColors.faint)),
                    Text('以现场实际为准',
                        style: TextStyle(
                            fontSize: 9.5, color: AppColors.faint)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _aboutCard(Spot spot) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: AppTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SectionTitle('这里有什么'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: spot.facilities
                .map((String f) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F7F2),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(Icons.check,
                              size: 12, color: AppColors.green2),
                          const SizedBox(width: 5),
                          Text(f,
                              style: const TextStyle(
                                  fontSize: 11, color: Color(0xFF4E6455))),
                        ],
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 13),
          Text(spot.description,
              style: const TextStyle(
                  fontSize: 12.5, height: 1.8, color: Color(0xFF526357))),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.orangeLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Icon(Icons.auto_awesome,
                    size: 15, color: Color(0xFF9B6531)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('随缘提示 · ${spot.tip}',
                      style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.7,
                          color: Color(0xFF9B6531))),
                ),
              ],
            ),
          ),
          const SizedBox(height: 11),
          Row(
            children: <Widget>[
              const Icon(Icons.access_time, size: 13, color: AppColors.sub),
              const SizedBox(width: 5),
              Text('开放时间：${spot.openTime}',
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.sub)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _reviews(BuildContext context, AppState state, Spot spot) {
    final distribution =
        const RecommendationService().ratingDistribution(spot.rating);
    final visible = state.reviewService.filter(spot.reviews, state.reviewFilter);
    final hiddenCount = spot.reviews.where((Review r) => r.isHidden).length;
    final filters = <(ReviewFilter, String)>[
      (ReviewFilter.all, '全部'),
      (ReviewFilter.verified, '已打卡认证'),
      (ReviewFilter.withPhoto, '有实拍图'),
      (ReviewFilter.latest, '最新'),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: AppTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionTitle(
            '游客评价',
            trailing: GestureDetector(
              onTap: () => _onWriteReview(context, state, spot),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: state.isChecked(spot.id)
                      ? AppColors.green
                      : const Color(0xFFF2F6F1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text('写评价',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: state.isChecked(spot.id)
                          ? Colors.white
                          : AppColors.sub,
                    )),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(spot.rating.toStringAsFixed(1),
                      style: const TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                          color: AppColors.green)),
                  const SizedBox(height: 5),
                  StarRating(value: spot.rating, size: 13),
                  const SizedBox(height: 5),
                  Text(spot.ratingCount > 0 ? '${spot.ratingCount} 条评价' : '暂无本站评价',
                      style: const TextStyle(
                          fontSize: 9.5, color: AppColors.faint)),
                ],
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  children: List<Widget>.generate(5, (int i) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: <Widget>[
                          Text('${5 - i}★',
                              style: const TextStyle(
                                  fontSize: 9, color: AppColors.faint)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: distribution[i] / 100,
                                minHeight: 5,
                                backgroundColor: const Color(0xFFEDF1EA),
                                valueColor:
                                    const AlwaysStoppedAnimation<Color>(
                                        AppColors.gold),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 26,
                            child: Text('${distribution[i]}%',
                                style: const TextStyle(
                                    fontSize: 9, color: AppColors.faint)),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: filters
                  .map((e) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: GestureDetector(
                          onTap: () => state.setReviewFilter(e.$1),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: state.reviewFilter == e.$1
                                  ? AppColors.green
                                  : const Color(0xFFF2F6F1),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(e.$2,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: state.reviewFilter == e.$1
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: state.reviewFilter == e.$1
                                      ? Colors.white
                                      : const Color(0xFF5C6C61),
                                )),
                          ),
                        ),
                      ))
                  .toList(),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F8F3),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Icon(Icons.gpp_good_outlined,
                    size: 13, color: AppColors.green2),
                const SizedBox(width: 6),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: const TextStyle(
                          fontSize: 9.5,
                          height: 1.6,
                          color: Color(0xFF8A9A8E)),
                      children: <TextSpan>[
                        const TextSpan(
                            text: '社区监督 · ',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.green2)),
                        TextSpan(
                          text: '觉得评价与现场不符，点「不实」。累计 '
                              '${ReviewPolicy.hideThreshold} 次且明显多于赞时自动折叠，'
                              '隐藏后仍可手动展开。当前 $hiddenCount 条已折叠。',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (visible.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(
                  child: Text('这个筛选下还没有评价',
                      style: TextStyle(fontSize: 11, color: AppColors.faint))),
            )
          else
            ...visible.map((Review r) => ReviewTile(
                  review: r,
                  onPhotoTap: (String path) => _openPhoto(context, path),
                )),
          if (!state.isChecked(spot.id))
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                '只有在现场通过定位打卡的游客才能评分与写评价，避免没来过的人刷分。',
                style: TextStyle(
                    fontSize: 10, height: 1.6, color: AppColors.faint),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bottomBar(BuildContext context, AppState state, Spot spot) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 11, 18, 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            GestureDetector(
              onTap: () => state.toggleFavorite(spot.id),
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: state.isFavorite(spot.id)
                      ? AppColors.redLight
                      : Colors.white,
                  border: Border.all(color: AppColors.line),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  state.isFavorite(spot.id)
                      ? Icons.favorite
                      : Icons.favorite_border,
                  size: 20,
                  color: state.isFavorite(spot.id)
                      ? AppColors.red
                      : AppColors.sub,
                ),
              ),
            ),
            const SizedBox(width: 9),
            GestureDetector(
              onTap: () => _onWriteReview(context, state, spot),
              child: Container(
                width: 84,
                height: 46,
                decoration: BoxDecoration(
                  color: state.isChecked(spot.id)
                      ? AppColors.orangeLight
                      : const Color(0xFFF2F5F0),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(Icons.star_outline,
                        size: 16,
                        color: state.isChecked(spot.id)
                            ? AppColors.orange
                            : AppColors.sub),
                    Text('评价',
                        style: TextStyle(
                            fontSize: 10,
                            color: state.isChecked(spot.id)
                                ? AppColors.orange
                                : AppColors.sub)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: () => _navigate(context, spot),
                  icon: const Icon(Icons.navigation_outlined, size: 17),
                  label: const Text('高德导航前往',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.green,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label, this.orange = false});
  final String value;
  final String label;
  final bool orange;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        decoration: const BoxDecoration(
          border: Border(right: BorderSide(color: AppColors.line)),
        ),
        child: Column(
          children: <Widget>[
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: orange ? AppColors.orange : AppColors.green)),
            const SizedBox(height: 4),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 9.5, color: AppColors.faint)),
          ],
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.75),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label,
          style: const TextStyle(fontSize: 9.5, color: Color(0xFF6E8874))),
    );
  }
}
