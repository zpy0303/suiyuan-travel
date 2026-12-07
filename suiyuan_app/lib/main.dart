import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'config/backend_config.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 先读出用户手动保存的服务器地址，再建 AppState：
  // 否则首个请求会打到编译期地址上，白白失败一次。
  await BackendConfig.loadOverride();
  runApp(
    ChangeNotifierProvider<AppState>(
      create: (BuildContext context) => AppState(),
      child: const SuiyuanApp(),
    ),
  );
}
