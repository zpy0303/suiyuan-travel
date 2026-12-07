import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:suiyuan_travel/screens/login_screen.dart';
import 'package:suiyuan_travel/state/app_state.dart';

Widget harness(AppState state) {
  return ChangeNotifierProvider<AppState>.value(
    value: state,
    child: const MaterialApp(home: LoginScreen()),
  );
}

void main() {
  testWidgets('默认进入登录模式，账号框同时接受手机号与账号名', (WidgetTester tester) async {
    final state = AppState();
    await tester.pumpWidget(harness(state));

    // 品牌名是 Text.rich（随缘 + 旅行 两段），用 textContaining 匹配
    expect(find.textContaining('随缘'), findsWidgets);
    expect(find.text('登录'), findsNWidgets(2)); // 顶部 Tab + 提交按钮
    expect(find.text('注册'), findsOneWidget);
    expect(find.text('手机号 / 账号名'), findsOneWidget);
    expect(find.text('自定义账号名'), findsNothing); // 登录态不显示类型切换
    expect(find.text('先随便逛逛（游客模式）'), findsOneWidget);
  });

  testWidgets('登录时账号框不能用数字键盘（否则账号名用户登录不了）',
      (WidgetTester tester) async {
    final state = AppState();
    await tester.pumpWidget(harness(state));

    final TextField field = tester.widget<TextField>(find.byType(TextField).at(0));
    expect(field.keyboardType, isNot(TextInputType.phone));

    // 真正的回归点：字母要能落进输入框
    await tester.enterText(find.byType(TextField).at(0), 'luren_jia');
    await tester.pump();
    expect(find.text('luren_jia'), findsOneWidget);
  });

  testWidgets('切到自定义账号名后可以输入英文', (WidgetTester tester) async {
    final state = AppState();
    await tester.pumpWidget(harness(state));

    await tester.tap(find.text('注册'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义账号名'));
    await tester.pumpAndSettle();

    final TextField field = tester.widget<TextField>(find.byType(TextField).at(0));
    expect(field.keyboardType, TextInputType.text);

    await tester.enterText(find.byType(TextField).at(0), 'luren_jia');
    await tester.pump();
    expect(find.text('luren_jia'), findsOneWidget);
  });

  testWidgets('切到注册后出现账号类型、昵称与协议勾选', (WidgetTester tester) async {
    final state = AppState();
    await tester.pumpWidget(harness(state));

    await tester.tap(find.text('注册'));
    await tester.pumpAndSettle();

    expect(find.text('手机号注册'), findsOneWidget);
    expect(find.text('自定义账号名'), findsOneWidget);
    expect(find.text('昵称（可选）'), findsOneWidget);
    expect(find.text('注册并进入'), findsOneWidget);
    expect(find.byType(Checkbox), findsOneWidget);
  });

  testWidgets('切到账号名注册后输入框提示随之变化', (WidgetTester tester) async {
    final state = AppState();
    await tester.pumpWidget(harness(state));

    await tester.tap(find.text('注册'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义账号名'));
    await tester.pumpAndSettle();

    expect(find.text('账号名'), findsOneWidget);
    expect(find.text('3~20 位，字母/数字/下划线/汉字'), findsOneWidget);
  });

  testWidgets('空表单提交给出具体错误而不是发请求', (WidgetTester tester) async {
    final state = AppState();
    await tester.pumpWidget(harness(state));

    await tester.tap(find.widgetWithText(ElevatedButton, '登录'));
    await tester.pumpAndSettle();

    expect(state.authError, '请输入手机号或账号名');
    expect(find.text('请输入手机号或账号名'), findsWidgets);
  });

  testWidgets('注册未勾选协议时被拦下', (WidgetTester tester) async {
    final state = AppState();
    await tester.pumpWidget(harness(state));

    await tester.tap(find.text('注册'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '13800001111');
    await tester.enterText(find.byType(TextField).at(1), 'sy2026abc');
    await tester.tap(find.text('注册并进入'));
    await tester.pumpAndSettle();

    expect(state.authError, '请先阅读并同意用户协议与隐私政策');
  });

  testWidgets('弱密码在本地就被拦下', (WidgetTester tester) async {
    final state = AppState();
    await tester.pumpWidget(harness(state));

    await tester.tap(find.text('注册'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '13800001111');
    await tester.enterText(find.byType(TextField).at(1), '12345678');
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.text('注册并进入'));
    await tester.pumpAndSettle();

    expect(state.authError, '密码需同时包含字母和数字');
  });
}
