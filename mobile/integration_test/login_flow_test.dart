import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nevermiss_mobile/api/nm_api.dart';
import 'package:nevermiss_mobile/core/auth_store.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_account.dart';

/// P0 真机/模拟器端到端：真实后端登录 + 设置页真实数据。
///
/// 需要 `adb reverse tcp:8080 tcp:8080`（或 NM_API_BASE_URL 指向可达后端）。
/// 这个测试**故意访问真实服务**：P0 的目的就是证明真机链路通，mock 掉就失去意义。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('真实登录并读取设置页数据来源', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await AuthStore.instance.clearLoginUser();

    // 1) 真实登录接口（密码登录，免密默认关闭）
    final client = NmClient();
    final auth = AuthApi(client);
    final user = await auth.loginByMobile(testMobile, password: testPassword);
    expect(user['accountId'], isNotNull, reason: '登录必须返回 accountId');
    expect('${user['token']}'.isNotEmpty, isTrue, reason: '登录必须返回 token');

    // 2) 落库并验证三重校验
    expect(await AuthStore.instance.saveLoginUser(user), isTrue);
    expect(await AuthStore.instance.hasLoginUser(), isTrue,
        reason: 'accountId+token+userInfo.accountId 三者一致才应判定已登录');

    // 3) 用真实 token 拉设置页数据来源
    final stats = await GroupSourcesApi(client).fetchStats();
    expect(stats.sourceCount, greaterThanOrEqualTo(0));
    expect(stats.monitoringEnabledCount, lessThanOrEqualTo(stats.sourceCount),
        reason: '开启数不得大于总数');

    // 4) UI 冒烟
    await tester.pumpWidget(const NeverMissApp());
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(find.text('设置'), findsWidgets);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
