import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/auth_store.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/features/login/login_page.dart';
import 'package:nevermiss_mobile/main.dart';
import 'package:nevermiss_mobile/ui/nm_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 回归：`NmPage` 必须自带 Material 祖先。
///
/// 真实发生过的崩溃：`NmPage` 原先只返回 `DecoratedBox`，而 `NmField`
/// 内部是 `TextField`，后者要求树上有 Material 祖先。工作台分支在
/// `Scaffold` 里所以正常，**登录页没有 Scaffold，真机一打开就抛
/// "No Material widget found"**。
///
/// 为什么此前没被发现：集成测试**直接注入登录态、跳过登录页**，只覆盖了
/// Scaffold 内的页面。这是覆盖方式的结构性盲区，本文件专门补上。
///
/// 断言方式说明：不用全局 `FlutterError.onError` 收集——在缺少 Material
/// 时框架会持续重试渲染并刷屏，导致测试挂死而非干脆失败。改为检查
/// **结构事实**（树上有 Material 祖先）加 `tester.takeException()`，
/// 失败时立即给出明确原因。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 树上是否存在 Material 祖先（这正是 TextField 的要求）。
  bool hasMaterialAncestor(WidgetTester tester, Finder of) {
    return find
        .ancestor(of: of, matching: find.byType(Material))
        .evaluate()
        .isNotEmpty;
  }

  testWidgets('NmPage 自带 Material 祖先', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        // 刻意不套 Scaffold —— 复现登录页的真实结构。
        home: NmPage(
          child: TextField(controller: TextEditingController()),
        ),
      ),
    );
    await tester.pump();

    final field = find.byType(TextField);
    expect(field, findsOneWidget);
    expect(
      hasMaterialAncestor(tester, field),
      isTrue,
      reason: 'TextField 要求 Material 祖先；NmPage 必须自己提供',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('NmPage 可承载 Switch 与按钮（同为 Material 组件）', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NmPage(
          child: Column(
            children: [
              Switch(value: true, onChanged: (_) {}),
              FilledButton(onPressed: () {}, child: const Text('按钮')),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    for (final t in [find.byType(Switch), find.byType(FilledButton)]) {
      expect(hasMaterialAncestor(tester, t), isTrue);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('登录页在无 Scaffold 祖先下完整渲染', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await AuthStore.instance.clearLoginUser();

    await tester.pumpWidget(
      MaterialApp(home: LoginPage(client: NmClient(), onLoggedIn: () {})),
    );
    await tester.pump();

    expect(find.text('NeverMiss'), findsOneWidget);
    expect(find.text('手机号登录'), findsOneWidget);
    expect(find.text('登录密码'), findsOneWidget);
    expect(find.text('进入工作台'), findsOneWidget);

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    expect(
      hasMaterialAncestor(tester, find.byKey(const ValueKey('login-mobile-field'))),
      isTrue,
      reason: '登录页的手机号输入框必须有 Material 祖先',
    );
    expect(
      hasMaterialAncestor(tester, find.byKey(const ValueKey('login-password-field'))),
      isTrue,
      reason: '登录页的密码输入框必须有 Material 祖先',
    );
    expect(tester.takeException(), isNull, reason: '登录页渲染不应抛异常');
  });

  testWidgets('未登录时根组件停在登录页', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await AuthStore.instance.clearLoginUser();

    await tester.pumpWidget(const NeverMissApp());
    await tester.pump();

    expect(find.text('手机号登录'), findsOneWidget, reason: '未登录必须停在登录页');
    expect(tester.takeException(), isNull);
  });

  testWidgets('登录页手机号与密码输入可用', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(home: LoginPage(client: NmClient(), onLoggedIn: () {})),
    );
    await tester.pump();

    await tester.enterText(
      find.byKey(const ValueKey('login-mobile-field')),
      '13800138000',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login-password-field')),
      'NeverMiss123!',
    );
    await tester.pump();

    expect(find.text('13800138000'), findsOneWidget);
    expect(find.text('请输入正确的 11 位手机号'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
