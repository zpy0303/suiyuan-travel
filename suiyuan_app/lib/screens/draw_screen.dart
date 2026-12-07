import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import 'detail_screen.dart';

class DrawScreen extends StatefulWidget {
  const DrawScreen({super.key});

  @override
  State<DrawScreen> createState() => _DrawScreenState();
}

class _DrawScreenState extends State<DrawScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 650));
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _draw() {
    _pulse.forward(from: 0);
    context.read<AppState>().draw();
  }

  void _openSpot(Spot spot) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (BuildContext context) => DetailScreen(spotId: spot.id),
    ));
  }

  void _onResultTap(AppState state) {
    final spot = state.current;
    if (spot == null) return;
    if (!state.revealedDraw) {
      state.revealDraw();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('缘分揭晓 · 祝你玩得开心'),
        duration: Duration(seconds: 2),
      ));
      return;
    }
    _openSpot(spot);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Padding(
            padding: AppTheme.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SizedBox(height: 8),
                _locationHeader(state),
                const SizedBox(height: 12),
                const Text.rich(
                  TextSpan(
                    text: '不设',
                    style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink),
                    children: <TextSpan>[
                      TextSpan(
                          text: '目的地',
                          style: TextStyle(color: AppColors.orange)),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                const Text('今天往哪走，交给缘分决定。',
                    style: TextStyle(fontSize: 12, color: AppColors.sub)),
                const SizedBox(height: 12),
                _filterChips(state),
                Padding(
                  padding: const EdgeInsets.only(left: 2, bottom: 2),
                  child: Text(
                    '半径 ${state.filter.radiusLabel} · 候选 ${state.candidateCount} 处',
                    style: const TextStyle(fontSize: 10.5, color: AppColors.faint),
                  ),
                ),
                _orb(state),
                const SizedBox(height: 10),
                SectionTitle(
                  '今日缘分',
                  trailing: Text(
                    state.current == null
                        ? '尚未抽取'
                        : '第 ${state.draws} 次',
                    style:
                        const TextStyle(fontSize: 11, color: AppColors.faint),
                  ),
                ),
                const SizedBox(height: 10),
                if (state.current == null)
                  EmptyHint(
                    state.drawEmptyHint == null ? '缘分还没来' : '这个范围里没有缘分',
                    subtitle: state.drawEmptyHint ??
                        '点一下上面的圆盘，看看今天该往哪走',
                    icon: state.drawEmptyHint == null
                        ? Icons.auto_awesome
                        : Icons.radar,
                  )
                else
                  DrawResultCard(
                    spot: state.current!,
                    blurred: !state.revealedDraw,
                    highRatedFirst: state.highRatedFirst,
                    onTap: () => _onResultTap(state),
                  ),
                if (state.current != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _draw,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.green,
                            side: const BorderSide(color: AppColors.line),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          child: const Text('再来一次',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => state.revealedDraw
                              ? _openSpot(state.current!)
                              : _onResultTap(state),
                          icon: const Icon(Icons.navigation_outlined, size: 16),
                          label: const Text('就去处这儿',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.green,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _locationHeader(AppState state) {
    final fix = state.fix;
    // 定位失败时不能继续显示「杭州黄龙」这种默认位置，否则用户会以为定位成功了
    final String label;
    if (fix == null) {
      label = state.locating ? '正在定位…' : '定位不可用 · 示例位置';
    } else if (fix.city.isEmpty && fix.district.isEmpty) {
      // 未配置高德 Web Key 时没有逆地理地址，直接显示坐标，用户才能确认定位真的生效
      label = fix.address.isNotEmpty ? fix.address : '已定位 ${fix.coordinateLabel}';
    } else {
      label = <String>[fix.city, fix.placeLabel]
          .where((String e) => e.isNotEmpty)
          .join(' · ');
    }
    final channelLabel = state.locationService.usingAmap ? '高德定位' : '系统定位';
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(Icons.place_outlined,
                      size: 12, color: AppColors.sub),
                  const SizedBox(width: 3),
                  Text('当前定位 · $channelLabel',
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.sub)),
                ],
              ),
              const SizedBox(height: 3),
              Row(
                children: <Widget>[
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                  if (state.fix != null) ...<Widget>[
                    const SizedBox(width: 5),
                    const Icon(Icons.check_circle,
                        size: 14, color: AppColors.green2),
                  ],
                ],
              ),
              if (state.locationError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(state.locationError!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11,
                          height: 1.25,
                          color: AppColors.orange)),
                ),
            ],
          ),
        ),
        IconButton(
          onPressed: () => context.read<AppState>().retryLocation(),
          icon: state.locating
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.my_location, color: AppColors.green),
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            shape: const CircleBorder(),
          ),
        ),
      ],
    );
  }

  Widget _filterChips(AppState state) {
    final types = <(SpotType?, String)>[
      (null, '全部'),
      (SpotType.sight, '景点'),
      (SpotType.camp, '露营地'),
      (SpotType.van, '床车地'),
    ];
    final costs = <(CostMode, String)>[
      (CostMode.all, '不限费用'),
      (CostMode.freeOnly, '只看免费'),
      (CostMode.paidOnly, '收费也可'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              ...types.map((e) => AppChip(
                    label: e.$2,
                    selected: state.filter.type == e.$1,
                    onTap: () => state.setType(e.$1),
                  )),
              Container(
                  width: 1,
                  height: 20,
                  color: AppColors.line,
                  margin: const EdgeInsets.only(right: 8, bottom: 8)),
              ...costs.map((e) => AppChip(
                    label: e.$2,
                    selected: state.filter.cost == e.$1,
                    onTap: () => state.setCost(e.$1),
                  )),
              AppChip(
                label: '有空位',
                selected: state.filter.parkingOnly,
                onTap: () => state.setParkingOnly(!state.filter.parkingOnly),
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: RadiusChips(
            value: state.filter.maxDistanceKm,
            onChanged: state.setRadius,
          ),
        ),
      ],
    );
  }

  Widget _orb(AppState state) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (BuildContext context, Widget? child) {
            final t = _pulse.value;
            final scale = 1 + 0.09 * math.sin(t * math.pi);
            return Transform.scale(scale: scale, child: child);
          },
          child: GestureDetector(
            onTap: _draw,
            child: Container(
              width: 178,
              height: 178,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(
                  center: Alignment(-0.35, -0.4),
                  colors: <Color>[
                    Color(0xFF5AA981),
                    Color(0xFF2F7857),
                    Color(0xFF1C5540),
                  ],
                  stops: <double>[0, 0.45, 1],
                ),
                border: Border.all(color: Colors.white, width: 8),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: const Color(0xFF1E5A3E).withValues(alpha:0.3),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(Icons.explore_outlined, size: 34, color: Colors.white),
                  SizedBox(height: 8),
                  Text('随缘一抽',
                      style: TextStyle(
                          fontSize: 19,
                          letterSpacing: 3,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)),
                  SizedBox(height: 4),
                  Text('TAP TO WANDER',
                      style: TextStyle(
                          fontSize: 9, letterSpacing: 1.5, color: Colors.white70)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
