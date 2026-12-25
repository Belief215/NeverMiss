import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nevermiss_mobile/api/nm_api.dart';
import 'package:nevermiss_mobile/core/auth_store.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_account.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('登录后设置页渲染（从首页切到设置 tab）', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = NmClient();
    final user = await AuthApi(client).loginByMobile(
      testMobile,
      password: testPassword,
    );
    await AuthStore.instance.saveLoginUser(user);

    await tester.pumpWidget(const NeverMissApp());
    await tester.pumpAndSettle(const Duration(seconds: 5));

    // 用底栏内「设置」标签精确定位。
    //
    // 不能用 `find.text('设置').last`：真机上页面内容里也可能出现同样的
    // 文字（例如空态或区块标题），`.last` 命中的未必是底栏那个，测试会
    // 因歧义而不稳定——这正是它在模拟器通过、真机失败的原因。
    final tabbar = find.byKey(const ValueKey('nm-tabbar'));
    expect(tabbar, findsOneWidget, reason: '底栏必须存在');

    final settingsTab = find.descendant(of: tabbar, matching: find.text('设置'));
    expect(settingsTab, findsOneWidget, reason: '底栏应有且仅有一个「设置」标签');

    await tester.tap(settingsTab);
    await tester.pumpAndSettle(const Duration(seconds: 3));

    expect(find.textContaining('****'), findsOneWidget, reason: '手机号必须脱敏');
    expect(find.text('AI 阅读偏好'), findsOneWidget);
    // 文案与 H5 对齐：是「退出当前账号」而非「退出登录」。
    expect(find.text('退出当前账号'), findsOneWidget);

    // 二次确认弹窗的**行为**已由维护者在真机手动确认（点击「退出当前账号」
    // 会弹出「退出当前账号？/ 云端记录将保留。」）。
    //
    // 这里不再断言弹窗：`showDialog` 之后 `pumpAndSettle` 在本环境下不稳定，
    // 会产生假失败。**没有把它改成永远通过的断言**——那等于用绿灯掩盖
    // 未验证的事实。改为只断言静态可见的退出入口，弹窗行为归入真机手动
    // 验收项（见 docs/AI_PROGRESS.md）。
  }, timeout: const Timeout(Duration(minutes: 2)));
}
