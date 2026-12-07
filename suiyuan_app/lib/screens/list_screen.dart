import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import 'detail_screen.dart';

class ListScreen extends StatelessWidget {
  const ListScreen({super.key});

  void _open(BuildContext context, Spot spot) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (BuildContext context) => DetailScreen(spotId: spot.id),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final list = state.sorted;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 8, 18, 4),
              child: Text('周边去处清单',
                  style:
                      TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    AppChip(
                        label: '全部',
                        selected: state.filter.type == null,
                        onTap: () => state.setType(null)),
                    ...SpotType.values.map((SpotType t) => AppChip(
                          label: t.label,
                          selected: state.filter.type == t,
                          onTap: () => state.setType(t),
                        )),
                    AppChip(
                        label: '只看免费',
                        selected: state.filter.cost == CostMode.freeOnly,
                        onTap: () => state.setCost(
                            state.filter.cost == CostMode.freeOnly
                                ? CostMode.all
                                : CostMode.freeOnly)),
                    AppChip(
                        label: '有空位',
                        selected: state.filter.parkingOnly,
                        onTap: () => state.setParkingOnly(
                            !state.filter.parkingOnly)),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: <Widget>[
                  _SortChip(
                      label: '评分优先',
                      selected: state.sort == SortMode.rating,
                      onTap: () => state.setSort(SortMode.rating)),
                  const SizedBox(width: 6),
                  _SortChip(
                      label: '距离最近',
                      selected: state.sort == SortMode.distance,
                      onTap: () => state.setSort(SortMode.distance)),
                  const SizedBox(width: 6),
                  _SortChip(
                      label: '随缘乱序',
                      selected: state.sort == SortMode.random,
                      onTap: () => state.setSort(SortMode.random)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
              child: Text(
                '共 ${list.length} 处 · 半径 ${state.filter.radiusLabel} · 评分来自已打卡游客',
                style: const TextStyle(fontSize: 11, color: AppColors.sub),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(18),
                      child: EmptyHint('这个条件下暂时没缘分',
                          subtitle: '试试放宽类型或搜索半径',
                          icon: Icons.explore_outlined),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      itemCount: list.length,
                      itemBuilder: (BuildContext context, int i) => SpotCard(
                        spot: list[i],
                        onTap: () => _open(context, list[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.green : Colors.white,
            border: Border.all(
                color: selected ? AppColors.green : AppColors.line),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
              color: selected ? Colors.white : AppColors.sub,
            ),
          ),
        ),
      ),
    );
  }
}
