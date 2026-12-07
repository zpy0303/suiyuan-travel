import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/amap_config.dart';
import '../config/app_theme.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
          children: <Widget>[
            const Text('我的随缘',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            _AccountCard(user: state.authUser),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                _Stat(label: '抽卡次数', value: '${state.draws}'),
                _Stat(label: '收藏', value: '${state.favorites.length}'),
                _Stat(label: '已打卡', value: '${state.checkins.length}'),
                _Stat(label: '我的评价', value: '${state.myReviews}'),
              ],
            ),
            const SizedBox(height: 18),
            const _GroupTitle('抽卡偏好'),
            _SettingsCard(children: <Widget>[
              _SwitchRow(
                icon: Icons.star_outline,
                title: '高分优先',
                subtitle: '评分越高的景点越容易被抽中',
                value: state.highRatedFirst,
                onChanged: (bool v) => state.setPreference('highRatedFirst', v),
              ),
              _SwitchRow(
                icon: Icons.confirmation_number_outlined,
                title: '免费优先',
                subtitle: '提高免费点位被抽中的概率',
                value: state.freeFirst,
                onChanged: (bool v) => state.setPreference('freeFirst', v),
              ),
              _SwitchRow(
                icon: Icons.visibility_off_outlined,
                title: '盲盒模式',
                subtitle: '抽中后先不揭晓，点击卡片才显示',
                value: state.blind,
                onChanged: (bool v) => state.setPreference('blind', v),
              ),
              _SwitchRow(
                icon: Icons.local_parking_outlined,
                title: '避开满位',
                subtitle: '自动跳过已无空位的营地 / 停车区',
                value: state.filter.hideFull,
                onChanged: (bool v) => state.setPreference('hideFull', v),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(15, 12, 15, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        const Text('随缘抽签半径',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600)),
                        Text(state.filter.radiusLabel,
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.green)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: RadiusChips(
                        value: state.filter.maxDistanceKm,
                        onChanged: state.setRadius,
                        showLabel: false,
                      ),
                    ),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 18),
            const _GroupTitle('账号'),
            _SettingsCard(children: <Widget>[
              if (state.loggedIn) ...<Widget>[
                _ActionRow(
                  icon: Icons.alternate_email,
                  title: '登录账号',
                  subtitle:
                      '${state.authUser!.accountTypeLabel} · ${state.authUser!.accountLabel}',
                ),
                _ActionRow(
                  icon: Icons.badge_outlined,
                  title: '修改昵称',
                  subtitle: '当前：${state.authUser!.nickname}',
                  onTap: () => _editNickname(context, state),
                ),
                _ActionRow(
                  icon: Icons.lock_outline,
                  title: '修改密码',
                  subtitle: '需要验证原密码，改完其他设备仍保持登录',
                  onTap: () => _changePassword(context, state),
                ),
                _ActionRow(
                  icon: Icons.logout,
                  title: '退出登录',
                  subtitle: '退出后本地缓存的账号信息会被清除',
                  danger: true,
                  onTap: () => _logout(context, state),
                ),
              ] else ...<Widget>[
                _ActionRow(
                  icon: Icons.person_outline,
                  title: '当前是游客模式',
                  subtitle: '打卡、评价照常可用；登录后可跨设备同步收藏与打卡',
                ),
                _ActionRow(
                  icon: Icons.login,
                  title: '登录 / 注册账号',
                  subtitle: '支持手机号，或自定义账号名',
                  highlight: true,
                  onTap: () => state.toLogin(),
                ),
              ],
            ]),
            const SizedBox(height: 18),
            const _GroupTitle('关于与合规'),
            _SettingsCard(children: <Widget>[
              _InfoRow(
                icon: state.online
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_off_outlined,
                title: '数据服务',
                subtitle: state.online
                    ? '已连接后端 · 打卡 / 评价 / 车位实时写入 MySQL + Redis'
                    : '离线演示模式 · 数据仅存本地，启动 server 后自动切换',
              ),
              _InfoRow(
                icon: Icons.place_outlined,
                title: '定位与地图服务',
                subtitle: '高德地图 SDK · ${state.fix == null ? '等待定位' : state.fix!.coordinateLabel}',
              ),
              _InfoRow(
                icon: Icons.gpp_good_outlined,
                title: '打卡位置校验',
                subtitle: '仅在实际到达 ${AmapConfig.checkinFenceMeters.round()} m 围栏内可打卡 · 服务端核验',
              ),
              _InfoRow(
                icon: Icons.map_outlined,
                title: '高德地图审图号',
                subtitle: state.approvalNumber ?? '打开地图页后自动读取',
              ),
              _InfoRow(
                icon: Icons.privacy_tip_outlined,
                title: '隐私合规',
                subtitle: '地图与定位 SDK 均已调用高德隐私合规接口',
              ),
              if (kDebugMode)
                _InfoRow(
                  icon: Icons.bug_report_outlined,
                  title: '演示模式',
                  subtitle: state.canSimulateArrival
                      ? '打卡弹层内可「模拟到达」（仅 debug 构建）'
                      : '已接入服务端打卡校验，无模拟后门',
                ),
            ]),
            const SizedBox(height: 14),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '实拍图片为演示素材，上线需替换为真实拍摄并授权的照片；'
                '收费与实时余位来自自有服务 / 场地方上报，请以现场公示为准。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10, height: 1.7, color: AppColors.faint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({this.user});
  final AuthUser? user;

  @override
  Widget build(BuildContext context) {
    final u = user;
    final nickname = u?.nickname ?? '随缘旅人';
    final subtitle = u == null
        ? '未登录'
        : u.isGuest
            ? '游客模式 · 登录后可同步收藏与打卡'
            : '${u.accountTypeLabel} · ${u.accountLabel}';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[Color(0xFF2F7857), Color(0xFF1C5540)],
        ),
        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
      child: Row(
        children: <Widget>[
          CircleAvatar(
            radius: 26,
            backgroundColor: _hexColor(u?.avatarColor ?? '#5B8F72'),
            child: Text(
              u?.avatarLetter ?? '缘',
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Colors.white),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(nickname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
                const SizedBox(height: 4),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(fontSize: 11, color: Colors.white70)),
              ],
            ),
          ),
          if (u != null && !u.isGuest)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text('信誉 ${u.reputation}',
                  style: const TextStyle(fontSize: 10, color: Colors.white)),
            ),
        ],
      ),
    );
  }
}

Color _hexColor(String hex) {
  final value = hex.replaceFirst('#', '');
  final parsed = int.tryParse(value, radix: 16);
  if (parsed == null) return AppColors.green2;
  return Color(0xFF000000 | (parsed & 0xFFFFFF));
}

Future<void> _editNickname(BuildContext context, AppState state) async {
  final controller = TextEditingController(text: state.authUser?.nickname ?? '');
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: const Text('修改昵称', style: TextStyle(fontSize: 16)),
      content: TextField(
        controller: controller,
        maxLength: 16,
        autofocus: true,
        decoration: const InputDecoration(
          hintText: '16 字以内',
          counterText: '',
        ),
      ),
      actions: <Widget>[
        TextButton(
            onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
        TextButton(
            onPressed: () => Navigator.pop(ctx, true), child: const Text('保存')),
      ],
    ),
  );
  final value = controller.text;
  controller.dispose();
  if (confirmed != true || !context.mounted) return;
  final ok = await state.updateNickname(value);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(ok ? '昵称已更新' : (state.authError ?? '更新失败')),
    behavior: SnackBarBehavior.floating,
  ));
}

Future<void> _changePassword(BuildContext context, AppState state) async {
  final oldCtrl = TextEditingController();
  final newCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  String? error;

  final submitted = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext ctx, StateSetter setInner) => AlertDialog(
        title: const Text('修改密码', style: TextStyle(fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: oldCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: '原密码'),
            ),
            TextField(
              controller: newCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: '新密码（至少 8 位，含字母和数字）'),
            ),
            TextField(
              controller: confirmCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: '确认新密码'),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(error!,
                    style: const TextStyle(fontSize: 11, color: AppColors.red)),
              ),
          ],
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
            onPressed: () {
              if (newCtrl.text != confirmCtrl.text) {
                setInner(() => error = '两次输入的新密码不一致');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('确认修改'),
          ),
        ],
      ),
    ),
  );

  final oldPassword = oldCtrl.text;
  final newPassword = newCtrl.text;
  oldCtrl.dispose();
  newCtrl.dispose();
  confirmCtrl.dispose();
  if (submitted != true || !context.mounted) return;

  final message = await state.changePassword(
      oldPassword: oldPassword, newPassword: newPassword);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(message ?? '密码已更新，下次登录请用新密码'),
    behavior: SnackBarBehavior.floating,
  ));
}

Future<void> _logout(BuildContext context, AppState state) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: const Text('退出登录', style: TextStyle(fontSize: 16)),
      content: const Text('退出后需要重新登录才能同步收藏与打卡记录，本机缓存会被清除。',
          style: TextStyle(fontSize: 12, height: 1.6)),
      actions: <Widget>[
        TextButton(
            onPressed: () => Navigator.pop(ctx, false), child: const Text('再想想')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('退出', style: TextStyle(color: AppColors.red)),
        ),
      ],
    ),
  );
  if (confirmed == true) await state.logout();
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.danger = false,
    this.highlight = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool danger;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? AppColors.red
        : (highlight ? AppColors.green2 : AppColors.green);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 11, 15, 11),
        child: Row(
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: danger ? AppColors.redLight : AppColors.greenLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 17, color: color),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: danger ? AppColors.red : AppColors.ink)),
                  const SizedBox(height: 3),
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 10, color: AppColors.faint)),
                ],
              ),
            ),
            if (onTap != null)
              Icon(Icons.chevron_right,
                  size: 18, color: danger ? AppColors.red : AppColors.faint),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: AppTheme.cardDecoration,
        child: Column(
          children: <Widget>[
            Text(value,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.green)),
            const SizedBox(height: 3),
            Text(label,
                style: const TextStyle(fontSize: 10, color: AppColors.sub)),
          ],
        ),
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 8),
        child: Text(title,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w700)),
      );
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppTheme.cardDecoration,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 10, 12, 10),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.greenLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: AppColors.green),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title,
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 10, color: AppColors.faint)),
              ],
            ),
          ),
          Switch(
            value: value,
            activeThumbColor: AppColors.green2,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 11, 15, 11),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.greenLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: AppColors.green),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title,
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 10, color: AppColors.faint)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
