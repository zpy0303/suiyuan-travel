import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'config/app_theme.dart';
import 'screens/login_screen.dart';
import 'screens/root_shell.dart';
import 'state/app_state.dart';

class SuiyuanApp extends StatelessWidget {
  const SuiyuanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '随缘旅行',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const AuthGate(),
    );
  }
}

/// 启动门禁：先恢复登录会话，未登录且未选择游客模式时停在登录页。
///
/// 放在这里而不是 RootShell 里，是因为 RootShell 会立刻申请定位权限；
/// 没登录就先弹定位授权，体验上很突兀。
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AppState>().init();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (!state.authReady) return const _Splash();
    if (state.loggedIn || state.guestMode) return const RootShell();
    return const LoginScreen();
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.explore_outlined, size: 40, color: AppColors.green),
            SizedBox(height: 14),
            Text('随缘旅行',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink)),
            SizedBox(height: 16),
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ],
        ),
      ),
    );
  }
}
