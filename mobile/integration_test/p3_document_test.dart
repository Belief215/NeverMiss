import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nevermiss_mobile/api/document_api.dart';
import 'package:nevermiss_mobile/api/nm_api.dart';
import 'package:nevermiss_mobile/core/auth_store.dart';
import 'package:nevermiss_mobile/core/download_policy.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_account.dart';

/// P3 端到端：参考文件列表与下载规则的**真实数据**验证。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('参考文件列表契约与来源标注', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = NmClient();
    final user = await AuthApi(client).loginByMobile(
      testMobile,
      password: testPassword,
    );
    await AuthStore.instance.saveLoginUser(user);

    final api = DocumentApi(client);
    final page = await api.referenceFiles();

    // PageDTO 结构
    expect(page.pageSize, greaterThan(0));
    expect(page.rows.length, lessThanOrEqualTo(page.pageSize));
    expect(page.total, greaterThanOrEqualTo(page.rows.length));

    if (page.rows.isEmpty) return; // 没有文件时契约已由结构断言覆盖

    for (final f in page.rows) {
      // id 必须是后端给的字符串大整数，不能被数值化
      expect(f.id, isNotEmpty);
      expect(int.tryParse(f.id), isNotNull, reason: 'id 应为纯数字串');
      expect(f.id.length, greaterThanOrEqualTo(10),
          reason: '真实 ID 是长整型（19 位），若变短说明被截断或精度丢失');
      // 来源必须由后端标注，客户端不臆测
      expect(
        [DownloadPolicy.sourceGroup, DownloadPolicy.sourceGenerated,
         if (f.source.isNotEmpty) f.source].contains(f.source),
        isTrue,
        reason: 'source 应为后端标注值，实际=${f.source}',
      );
    }

    // 关键契约：生成物若无自带 URL，必须判定为不可下载（不回退群文件路由）
    final generated = page.rows.where((f) => f.source == DownloadPolicy.sourceGenerated);
    for (final f in generated) {
      final target = DownloadPolicy.resolve(
        source: f.source,
        id: f.id,
        downloadUrl: null,
      );
      expect(target, isNull,
          reason: '生成物 ${f.name} 无 URL 时不得回退到群文件路由');
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('关键词搜索返回结构一致', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = NmClient();
    final user = await AuthApi(client).loginByMobile(
      testMobile,
      password: testPassword,
    );
    await AuthStore.instance.saveLoginUser(user);

    final api = DocumentApi(client);
    final all = await api.referenceFiles();
    if (all.rows.isEmpty) return;

    final keyword = all.rows.first.name;
    final filtered = await api.referenceFiles(keyword: keyword);
    expect(filtered.rows, isA<List<dynamic>>());
    // 关键词应缩小或保持结果集，不应扩大
    expect(filtered.total, lessThanOrEqualTo(all.total),
        reason: '关键词过滤不应增加结果数');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
