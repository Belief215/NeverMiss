import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nevermiss_mobile/api/home_api.dart';
import 'package:nevermiss_mobile/api/nm_api.dart';
import 'package:nevermiss_mobile/core/auth_store.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/main.dart';
import 'package:nevermiss_mobile/models/nm_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_account.dart';

/// P1 端到端：四个只读页面在真实后端下的契约与渲染。
/// 需要 `adb reverse tcp:8080 tcp:8080` 与运行中的后端。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('P1 四个只读页面的真实接口契约', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = NmClient();

    // 登录拿真实 token
    final user = await AuthApi(client).loginByMobile(
      testMobile,
      password: testPassword,
    );
    await AuthStore.instance.saveLoginUser(user);

    // 首页：摘要 + 任务 + 文件
    final home = HomeApi(client);
    final summary = await home.dailySummary();
    final s = DailySummary.fromJson(summary);
    expect(s.summaryDate, isNotEmpty, reason: '摘要必须带日期');
    if (s.summaryText.trim().isEmpty) {
      expect(s.hasText, isFalse, reason: '空文本必须判定为未生成，不得伪造成有内容');
    }

    final tasks = await home.keyTasks();
    final taskPage = PageDto<ExtractedItem>.fromJson(tasks, ExtractedItem.fromJson);
    expect(taskPage.pageSize, greaterThan(0));
    expect(taskPage.rows.length, lessThanOrEqualTo(taskPage.pageSize));

    // /home/today/file 返回 List（不是 PageDTO）——契约就以此为准。
    final files = await home.collectedFiles();
    expect(files, isA<List<dynamic>>());

    // 洞察：统计必须可解析（均为非负整数；待处理高优先级可跨天）
    final insight = InsightApi(client);
    final statsRaw = await insight.stats();
    final stats = InsightStats.tryParse(statsRaw);
    expect(stats, isNotNull, reason: '统计字段必须是三个非负整数');
    expect(stats!.highPriority, greaterThanOrEqualTo(0));
    expect(stats.analyzed, greaterThanOrEqualTo(0));

    final insightPage = await insight.tasksPage();
    expect(insightPage['rows'], isA<List<dynamic>>());

    // 历史：统计与列表口径一致（recordCount 应 >= 当前页行数）
    final history = HistoryApi(client);
    final hStatsRaw = await history.stats();
    final hStats = HistoryStats.tryParse(hStatsRaw);
    expect(hStats, isNotNull, reason: '历史统计字段必须是非负整数');
    final items = await history.items();
    final rows = items['rows'];
    expect(rows, isA<List<dynamic>>());
    expect(hStats!.recordCount, greaterThanOrEqualTo((rows as List).length),
        reason: '记录总数不得小于当前页行数');

    // 群聊：来源统计口径
    final groups = await GroupSourcesApiFull(client).list();
    final gStats = groups['stats'];
    expect(gStats, isA<Map>());
    final sc = (gStats as Map)['sourceCount'];
    final ec = gStats['monitoringEnabledCount'];
    expect(sc, isA<int>());
    expect(ec, isA<int>());
    expect(ec as int, lessThanOrEqualTo(sc as int), reason: '开启数不得大于总数');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('P1 页面在设备上真实渲染且无异常', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = NmClient();
    final user = await AuthApi(client).loginByMobile(
      testMobile,
      password: testPassword,
    );
    await AuthStore.instance.saveLoginUser(user);

    await tester.pumpWidget(const NeverMissApp());
    await tester.pumpAndSettle(const Duration(seconds: 5));

    // 首页是默认 tab
    expect(find.text('每日简报'), findsOneWidget);
    expect(find.text('TODAY / WORKSPACE'),
        findsOneWidget, reason: '首页 Today 信号行必须渲染');

    // 逐个切换四个 tab，确认渲染无异常
    for (final label in ['AI洞察', '历史', '群聊']) {
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle(const Duration(seconds: 4));
      expect(tester.takeException(), isNull, reason: '$label 页面渲染抛出异常');
    }
    // 群聊的 Source Health 标记
    expect(find.text('SOURCE HEALTH'), findsOneWidget);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
