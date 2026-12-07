import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/amap_config.dart';
import '../config/app_theme.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'common_widgets.dart';

const List<String> _starLabels = <String>[
  '',
  '很不满意',
  '不太满意',
  '一般般',
  '挺不错',
  '非常推荐',
];

void showCheckinSheet(BuildContext context, String spotId) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext context) => CheckinSheet(spotId: spotId),
  );
}

void showReviewSheet(BuildContext context, String spotId) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext context) => ReviewSheet(spotId: spotId),
  );
}

Widget _sheetShell({required Widget child}) => Container(
      decoration: const BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: child,
    );

Widget _sheetHeader(String title, VoidCallback onClose) => Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(title,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          GestureDetector(
            onTap: onClose,
            child: Container(
              width: 28,
              height: 28,
              decoration: const BoxDecoration(
                color: Color(0xFFEDF1EA),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, size: 15, color: AppColors.sub),
            ),
          ),
        ],
      ),
    );

/// 到点打卡：读取高德真实定位 → 距离 / 精度预检 → 服务端判定 → 发凭证。
/// 「模拟到达」只在 debug 构建且使用本地演示 API 时出现，release 包没有后门。
class CheckinSheet extends StatefulWidget {
  const CheckinSheet({super.key, required this.spotId});

  final String spotId;

  @override
  State<CheckinSheet> createState() => _CheckinSheetState();
}

class _CheckinSheetState extends State<CheckinSheet> {
  bool _busy = false;
  CheckinResult? _result;

  Future<void> _verify() async {
    final state = context.read<AppState>();
    final spot = state.byId(widget.spotId);
    if (spot == null) return;
    setState(() => _busy = true);
    final result = await state.checkIn(spot);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = result;
    });
    if (result.success) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('打卡成功！已解锁评价权限'),
        duration: Duration(seconds: 2),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final spot = state.byId(widget.spotId);
    if (spot == null) return const SizedBox.shrink();
    final fix = state.fix;
    final distance = fix == null
        ? null
        : haversineMeters(
            fix.latitude, fix.longitude, spot.latitude, spot.longitude);
    final inFence = distance != null &&
        distance <= AmapConfig.checkinFenceMeters &&
        fix!.accuracy <= AmapConfig.maxAcceptableAccuracyMeters &&
        !fix.coarseLike;
    final done = state.isChecked(spot.id);
    final result = _result;

    return _sheetShell(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _sheetHeader('到点打卡 · 定位核验', () => Navigator.pop(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
              child: Column(
                children: <Widget>[
                    const _Radar(),
                    Text(
                      done || (result?.success ?? false)
                          ? '打卡成功 · 已发凭证'
                          : result != null
                              ? '位置不符 · 打卡未通过'
                              : inFence
                                  ? '已进入打卡围栏'
                                  : '等待定位核验',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: done || (result?.success ?? false) || inFence
                            ? AppColors.green
                            : result != null
                                ? AppColors.red
                                : AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      result?.message ??
                          (fix == null
                              ? '尚未获取高德定位结果，请先授权定位权限'
                              : inFence
                                  ? '当前位置已落入 200 m 围栏，可以提交打卡。'
                                  : '点击按钮读取实际定位并与景点坐标比对，未到达则无法打卡。'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 10.5, height: 1.65, color: AppColors.sub),
                    ),
                    const SizedBox(height: 14),
                    _KvBox(rows: <_KvRow>[
                      _KvRow('目标 POI', spot.name),
                      _KvRow('景点坐标',
                          '${spot.latitude.toStringAsFixed(5)}, ${spot.longitude.toStringAsFixed(5)}'),
                      _KvRow('当前定位',
                          fix == null ? '未获取' : fix.coordinateLabel),
                      _KvRow(
                        '直线距离',
                        distance == null ? '—' : _fmt(distance),
                        warn: distance != null && distance > 200,
                        ok: distance != null && distance <= 200,
                      ),
                      _KvRow('定位精度',
                          fix == null ? '—' : '± ${fix.accuracy.round()} m'),
                      _KvRow('围栏半径 / 判定',
                          '${AmapConfig.checkinFenceMeters.round()} m · ${inFence ? "通过" : "不通过"}'),
                      _KvRow('校验方式', '服务端 Haversine'),
                    ]),
                    const SizedBox(height: 14),
                    if (!done)
                      _PrimaryButton(
                        label: _busy ? '正在核验定位…' : '核验定位并打卡',
                        icon: _busy ? null : Icons.gpp_good_outlined,
                        busy: _busy,
                        onTap: _busy ? null : _verify,
                      ),
                    if (!done && state.canSimulateArrival) ...<Widget>[
                      const SizedBox(height: 8),
                      _SecondaryButton(
                        label: state.demoApi.simulateArrival
                            ? '✓ 已模拟到达（点击取消）'
                            : '模拟到达景点附近（仅 debug 演示）',
                        onTap: () => state.setSimulateArrival(
                            !state.demoApi.simulateArrival),
                      ),
                    ],
                    if (done) ...<Widget>[
                      _PrimaryButton(
                        label: '去写五星评价',
                        icon: Icons.star_outline,
                        onTap: () {
                          Navigator.pop(context);
                          showReviewSheet(context, spot.id);
                        },
                      ),
                      const SizedBox(height: 8),
                      _SecondaryButton(
                        label: '完成',
                        onTap: () => Navigator.pop(context),
                      ),
                    ],
                    const SizedBox(height: 12),
                    const Text(
                      '正式版本：高精度定位 → 经纬度 / 精度 / 时间戳上报 → 服务端距离与反作弊校验，前端结果一律不采信。',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 9.5, height: 1.6, color: AppColors.faint),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(double meters) => meters >= 1000
      ? '${(meters / 1000).toStringAsFixed(2)} km'
      : '${meters.round()} m';
}

/// 写评价：必须持有该点位的打卡凭证，五星制 + 文字 + 可选实拍图。
class ReviewSheet extends StatefulWidget {
  const ReviewSheet({super.key, required this.spotId});

  final String spotId;

  @override
  State<ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<ReviewSheet> {
  int _stars = 0;
  bool _withPhoto = false;
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final state = context.read<AppState>();
    final spot = state.byId(widget.spotId);
    if (spot == null) return;
    if (_stars == 0) {
      _hint('请先点亮 1–5 颗星');
      return;
    }
    if (_controller.text.trim().length < 5) {
      _hint('评价至少写 5 个字，帮到下一个随缘的人');
      return;
    }
    final photos = _withPhoto ? <String>[spot.image] : <String>[];
    final ok = await state.addReview(spot, _stars, _controller.text, photos);
    if (!mounted) return;
    if (!ok) {
      _hint('需要先完成定位打卡才能评价');
      return;
    }
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('评价已发布 · 你给了 $_stars 星'),
      duration: const Duration(seconds: 2),
    ));
  }

  void _hint(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 2),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final spot = state.byId(widget.spotId);
    if (spot == null) return const SizedBox.shrink();

    return _sheetShell(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _sheetHeader('写下这次随缘', () => Navigator.pop(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
              child: Column(
                children: <Widget>[
                    Text(spot.name,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 5),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(Icons.check_circle,
                            size: 12, color: AppColors.green2),
                        SizedBox(width: 4),
                        Text('已通过定位打卡 · 评价将标记「已打卡认证」',
                            style: TextStyle(
                                fontSize: 10, color: AppColors.green2)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    StarPicker(
                        value: _stars,
                        onChanged: (int v) => setState(() => _stars = v)),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        _stars == 0
                            ? '点亮星星，给这次随缘打个分'
                            : _starLabels[_stars],
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.sub),
                      ),
                    ),
                    TextField(
                      controller: _controller,
                      maxLines: 4,
                      maxLength: 200,
                      decoration: InputDecoration(
                        hintText:
                            '这里最打动你的是什么？路况、人流、卫生、收费都可以说说…',
                        hintStyle: const TextStyle(
                            fontSize: 11.5, color: AppColors.faint),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.line),
                        ),
                      ),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        if (_withPhoto)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: Image.asset(spot.image,
                                height: 52, width: 52, fit: BoxFit.cover),
                          )
                        else
                          GestureDetector(
                            onTap: () => setState(() => _withPhoto = true),
                            child: Container(
                              height: 52,
                              width: 52,
                              decoration: BoxDecoration(
                                border: Border.all(
                                    color: const Color(0xFFC9D8CB),
                                    width: 1.5),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: const Icon(Icons.add_a_photo_outlined,
                                  size: 20, color: AppColors.sub),
                            ),
                          ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            _withPhoto
                                ? '已添加 1 张实拍图（演示素材）'
                                : '添加实拍图（可选），到现场拍一张更有参考价值',
                            style: const TextStyle(
                                fontSize: 10.5, color: AppColors.faint),
                          ),
                        ),
                        if (_withPhoto)
                          TextButton(
                            onPressed: () => setState(() => _withPhoto = false),
                            child: const Text('移除',
                                style: TextStyle(fontSize: 11)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _PrimaryButton(
                      label: '发布评价',
                      icon: Icons.check,
                      onTap: _submit,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '评分采用五星制，提交后计入该景点平均分，并影响后续随缘推荐权重。',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 9.5, color: AppColors.faint),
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

class _Radar extends StatefulWidget {
  const _Radar();

  @override
  State<_Radar> createState() => _RadarState();
}

class _RadarState extends State<_Radar> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(seconds: 2))
      ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        return SizedBox(
          width: 128,
          height: 128,
          child: CustomPaint(
            painter: _RadarPainter(_controller.value),
            child: const Center(
              child: CircleAvatar(
                radius: 7,
                backgroundColor: AppColors.green,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;
    final ring = Paint()
      ..color = const Color(0xFFBFDCC7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, maxR * 0.35, ring);
    canvas.drawCircle(center, maxR * 0.65, ring);
    canvas.drawCircle(center, maxR * 0.95, ring);
    final wave = Paint()
      ..color = AppColors.green2.withValues(alpha:0.7 * (1 - t))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, maxR * (0.2 + 0.75 * t), wave);
    final target = Paint()..color = AppColors.orange;
    canvas.drawCircle(
        Offset(center.dx + maxR * 0.55 * math.cos(0.7),
            center.dy - maxR * 0.55 * math.sin(0.7)),
        4.5,
        target);
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) => old.t != t;
}

class _KvRow {
  const _KvRow(this.label, this.value, {this.warn = false, this.ok = false});
  final String label;
  final String value;
  final bool warn;
  final bool ok;
}

class _KvBox extends StatelessWidget {
  const _KvBox({required this.rows});
  final List<_KvRow> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: rows
            .map((_KvRow r) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(r.label,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.sub)),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          r.value,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: r.warn
                                ? AppColors.red
                                : r.ok
                                    ? AppColors.green2
                                    : AppColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.busy = false,
  });
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.green,
          disabledBackgroundColor: const Color(0xFFC9D5CC),
          foregroundColor: Colors.white,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white))
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (icon != null) ...<Widget>[
                    Icon(icon, size: 16),
                    const SizedBox(width: 6),
                  ],
                  Text(label,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                ],
              ),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 42,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.green,
          side: const BorderSide(color: Color(0xFFD5E5D8)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(label,
            style:
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      ),
    );
  }
}
