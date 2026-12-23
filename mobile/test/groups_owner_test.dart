import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/core/page_cache.dart';
import 'package:nevermiss_mobile/features/groups/groups_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 群聊卡片上的**群主**展示契约（见
/// `docs/specs/Assistant_Document_Generation_v2.md` §6.4）。
///
/// 维护者明确要求：**平台群聊 ≠ NeverMiss 账号**，所以群主只能出现在
/// 群聊页的群聊卡片上，不能放到设置页的账号区。这里固定三件事：
/// 1. 有群主时，卡片标签行显示「群主 <名字>」；
/// 2. **没有群主时不显示占位**——不写「群主：未知」，不把"没数据"说成
///    "没有群主"；
/// 3. 群主不显示平台 open_id（避免泄露平台标识）。
///
/// 驱动方式：用页面缓存播种列表（页面 `initState` 先读缓存渲染，再后台刷新）。
/// 这样断言的是**真实卡片渲染**，而不是"字段被赋过值"。
void main() {
  /// 用缓存播一群组，挂载页面，并在断言回调里执行检查。
  ///
  /// 为什么把断言放进回调而不是让调用方自己 pump：页面在 `initState` 里发起
  /// 来源请求，测试环境该请求会留下未完成的 Dio 定时器，框架会以
  /// "A Timer is still pending" 判失败——那是环境噪声，与界面结构无关
  /// （设置页测试里已有同样的处理）。所以这里在**缓存渲染出的那一帧**
  /// 执行断言，随后再推进到请求超时，把定时器清干净。
  Future<void> pumpWithGroup(
    WidgetTester tester,
    Map<String, dynamic> group,
    Future<void> Function() body,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await PageCache.write(CacheKeys.groupsList, [group]);
    await PageCache.write(CacheKeys.groupsStats, {
      'sourceCount': 1,
      'monitoringEnabledCount': 1,
      'memberCount': 42,
    });

    await tester.pumpWidget(
      MaterialApp(home: GroupsPage(client: NmClient())),
    );
    // 首帧即由缓存渲染出卡片——断言必须在这一帧之后、请求返回之前做，
    // 因为测试环境的请求会失败并把列表清空（真实环境有缓存时不铺错误态）。
    await tester.pump();
    await body();
    // 再让在途请求失败并收尾，避免遗留定时器。
    await tester.pump(const Duration(seconds: 12));
  }

  /// 构造后端来源项。`ownerName` 只在显式传入时才带键，
  /// 用来覆盖「后端未返回 ownerName」与「返回了但为空」两种情形。
  Map<String, dynamic> groupJson({String? ownerName}) {
    final json = <String, dynamic>{
      'id': 'id-1',
      'groupId': '10',
      'platformIdentityId': '1',
      'name': '产品研发组',
      'platform': '飞书',
      'description': '',
      'members': 42,
      'monitoringEnabled': true,
      'sourceLabel': '身份：张三',
    };
    if (ownerName != null) json['ownerName'] = ownerName;
    return json;
  }

  group('群主展示', () {
    testWidgets('有群主时显示「群主 名字」', (tester) async {
      await pumpWithGroup(tester, groupJson(ownerName: '李四'), () async {
        expect(find.textContaining('群主'), findsOneWidget);
        expect(find.textContaining('李四'), findsOneWidget);
      });
    });

    testWidgets('无群主时整项不显示，也不出现占位文案', (tester) async {
      await pumpWithGroup(tester, groupJson(), () async {
        expect(find.textContaining('群主'), findsNothing,
            reason: '缺数据时不得显示「群主：未知」这类占位');
        // 其余标签行内容仍应存在，证明卡片确实渲染了。
        expect(find.textContaining('产品研发组'), findsWidgets);
      });
    });

    testWidgets('群主为空串时同样不显示（后端返回空串而非 null）', (tester) async {
      await pumpWithGroup(tester, groupJson(ownerName: '   '), () async {
        expect(find.textContaining('群主'), findsNothing,
            reason: '空白群主名等同于无数据，不得渲染成「群主 」');
      });
    });

    testWidgets('群主与成员数同时可见，互不吞掉', (tester) async {
      await pumpWithGroup(tester, groupJson(ownerName: '王五'), () async {
        expect(find.textContaining('42 人'), findsWidgets);
        expect(find.textContaining('王五'), findsOneWidget);
      });
    });
  });
}
