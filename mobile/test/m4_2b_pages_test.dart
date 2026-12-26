import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/auth_store.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/core/page_cache.dart';
import 'package:nevermiss_mobile/features/groups/groups_page.dart';
import 'package:nevermiss_mobile/features/history/history_detail_sheet.dart';
import 'package:nevermiss_mobile/features/history/history_page.dart';
import 'package:nevermiss_mobile/features/insights/insight_detail_sheet.dart';
import 'package:nevermiss_mobile/features/insights/insights_page.dart';
import 'package:nevermiss_mobile/features/login/login_page.dart';
import 'package:nevermiss_mobile/features/settings/settings_page.dart';
import 'package:nevermiss_mobile/models/nm_models.dart';
import 'package:nevermiss_mobile/ui/nm_bottom_sheet.dart';
import 'package:nevermiss_mobile/ui/nm_tokens.dart';
import 'package:nevermiss_mobile/ui/nm_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// M4-2b 其余页面 + 登录页 + 底部精简/洞察去重 守门测试。
///
/// 覆盖：
/// 1. HistoryPage（白底抬升 Memory Index、下拉刷新、HistoryDetailSheet 统一抽屉、标准屏/320px 窄屏）；
/// 2. GroupsPage（退役纯绿实底卡、保留 SOURCE HEALTH 与 900ms 计数、底部轻脚注替代 NmInfoCard）；
/// 3. SettingsPage（退役深黑账号卡、NmDialog 退出/下载目录、NmBottomSheet 数据使用说明、轻脚注替代 NmInfoCard）；
/// 4. LoginPage（Calm Signal 风格、标准屏/320px 窄屏零溢出）；
/// 5. InsightsPage（移除卡片冗余「标记处理」按钮、移除底部 NmInfoCard、详情抽屉头部提供兜底「标记处理」）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('HistoryPage 与 HistoryDetailSheet', () {
    Future<void> seedHistory() async {
      SharedPreferences.setMockInitialValues({});
      await PageCache.write(CacheKeys.historyStats, {
        'recordCount': 18,
        'fileCount': 6,
        'messageCount': 42,
        'groupCount': 3,
      });
      await PageCache.write(CacheKeys.historyTotal, 1);
      await PageCache.write(CacheKeys.historyRows, [
        {
          'id': 301,
          'title': '确认 M4-2b 其余页面迁移清单',
          'content': '历史、群聊、设置与登录页统一迁移至 Calm Signal Workbench',
          'itemType': 'TASK',
          'statusDesc': '待处理',
          'priority': 'P1',
          'groupName': 'NeverMiss 核心群',
          'aiReasoning': '群聊明确约定了 M4-2b 范围与验收口径。',
          'createdAt': '2026-12-25T10:30:00',
        },
      ]);
    }

    testWidgets('Memory Index 改用统一白底抬升信号卡且在 390/320 屏零溢出', (tester) async {
      for (final size in const [Size(390, 844), Size(320, 640)]) {
        await seedHistory();
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            theme: NmTheme.light(),
            home: HistoryPage(client: NmClient()),
          ),
        );
        await tester.pump();

        expect(find.byType(NmPageHeader), findsOneWidget);
        expect(find.text('历史记录'), findsOneWidget);
        expect(find.text('MEMORY INDEX'), findsOneWidget);
        expect(find.text('把重要的事找回来'), findsOneWidget);
        expect(find.text('确认 M4-2b 其余页面迁移清单'), findsOneWidget);

        final hero = tester.widget<Container>(
          find.byKey(const ValueKey('history-memory-index')),
        );
        final dec = hero.decoration as BoxDecoration;
        expect(dec.color, NmColors.light.surfaceCard);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 16));
      }
      await tester.binding.setSurfaceSize(null);
    });

    testWidgets('HistoryDetailSheet 走 NmBottomSheet.showDraggable 与 NmSheetHeader',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final record = ExtractedItem.fromJson(const {
        'id': 301,
        'title': '确认 M4-2b 其余页面迁移清单',
        'content': '详情正文内容',
        'itemType': 'TASK',
        'statusDesc': '待处理',
        'priority': 'P1',
        'groupName': 'NeverMiss 核心群',
        'aiReasoning': '群聊明确约定。',
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => HistoryDetailSheet.show(
                  context,
                  client: NmClient(),
                  record: record,
                ),
                child: const Text('打开记录详情'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开记录详情'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));

      expect(find.byType(NmSheetDragHandle), findsOneWidget);
      expect(find.byType(NmSheetHeader), findsOneWidget);
      expect(find.text('记录详情'), findsOneWidget);
      expect(find.text('AI 提取结果，请结合原始消息核实'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -320));
      await tester.pump();
      expect(find.text('原始上下文'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('GroupsPage', () {
    Future<void> seedGroups() async {
      SharedPreferences.setMockInitialValues({});
      await PageCache.write(CacheKeys.groupsStats, {
        'sourceCount': 2,
        'monitoringEnabledCount': 1,
        'memberCount': 58,
      });
      await PageCache.write(CacheKeys.groupsList, [
        {
          'id': '1-g1',
          'groupId': 'g1',
          'platformIdentityId': 1,
          'name': 'NeverMiss 核心研发群',
          'platform': 'feishu',
          'description': '日常研发与发版协作',
          'members': 42,
          'ownerName': '池鱼',
          'monitoringEnabled': true,
          'sourceLabel': '身份：研发测试',
        },
        {
          'id': '1-g2',
          'groupId': 'g2',
          'platformIdentityId': 1,
          'name': '历史归档群',
          'platform': 'slack',
          'description': '',
          'members': 16,
          'ownerName': '',
          'monitoringEnabled': false,
          'sourceLabel': '身份：研发测试',
        },
      ]);
    }

    testWidgets('退役纯绿实底卡、移除底部 NmInfoCard 且在 390/320 屏零溢出', (tester) async {
      for (final size in const [Size(390, 844), Size(320, 640)]) {
        await seedGroups();
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            theme: NmTheme.light(),
            home: GroupsPage(client: NmClient()),
          ),
        );
        await tester.pump();

        expect(find.byType(NmPageHeader), findsOneWidget);
        expect(find.byType(NmInfoCard), findsNothing);
        expect(find.text('添加来源'), findsNothing, reason: 'T6 已隐藏未接通流程的「添加来源」死按钮');
        expect(find.text('已连接群组'), findsOneWidget);
        expect(find.text('SOURCE HEALTH'), findsOneWidget);
        expect(find.text('NeverMiss 核心研发群'), findsOneWidget);
        expect(find.text('群主 池鱼'), findsOneWidget);
        expect(find.text('关闭接收仅隐藏当前客户端展示，不会停止组织侧采集与处理'), findsOneWidget);

        final hero = tester.widget<Container>(
          find.byKey(const ValueKey('groups-source-health')),
        );
        final dec = hero.decoration as BoxDecoration;
        expect(dec.color, NmColors.light.surfaceCard);
        expect(dec.color, isNot(NmTokens.green600));
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 16));
      }
      await tester.binding.setSurfaceSize(null);
    });
  });

  group('SettingsPage 与统一弹窗/抽屉', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AuthStore.instance.saveLoginUser({
        'token': 'test-token',
        'id': 10086,
        'nickname': '测试成员',
        'mobile': '13800138000',
      });
      await PageCache.write(CacheKeys.settingsSources, {
        'sourceCount': 3,
        'monitoringEnabledCount': 2,
      });
    });

    testWidgets('退役深黑账号卡与底部 NmInfoCard，弹窗和说明抽屉走统一组件', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: SettingsPage(client: NmClient(), onLoggedOut: () {}),
        ),
      );
      await tester.pump();

      expect(find.byType(NmPageHeader), findsOneWidget);
      expect(find.byType(NmInfoCard), findsNothing);
      expect(find.text('你的数据，由你决定'), findsOneWidget);

      final accountCard = tester.widget<Container>(
        find.byKey(const ValueKey('settings-account-card')),
      );
      final dec = accountCard.decoration as BoxDecoration;
      expect(dec.color, NmColors.light.surfaceCard);
      expect(dec.color, isNot(NmTokens.gray900));

      // 打开下载位置弹窗（NmDialog.show + StatefulWidget 输入控制器）
      await tester.ensureVisible(find.text('文件保存位置'));
      await tester.tap(find.text('文件保存位置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(find.text('设置下载位置'), findsOneWidget);
      expect(find.text('恢复默认'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));

      // 打开数据使用说明抽屉（NmBottomSheet.showCompact + NmSheetHeader）
      await tester.ensureVisible(find.text('数据使用说明'));
      await tester.tap(find.text('数据使用说明'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      expect(find.byType(NmSheetDragHandle), findsOneWidget);
      expect(find.byType(NmSheetHeader), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsNothing);
      expect(find.text('模型处理'), findsOneWidget);
      // 抽屉无冗余关闭叉号，直接点击遮罩或手势关闭
      await tester.tapAt(const Offset(195, 80));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));

      // 打开退出账号确认弹窗（NmDialog.show）
      await tester.ensureVisible(find.text('退出当前账号'));
      await tester.tap(find.text('退出当前账号'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(find.text('退出当前账号？'), findsOneWidget);
      expect(find.text('云端记录将保留。'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));

      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 16));
    });
  });

  group('InsightsPage 去重与精简', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await PageCache.write(CacheKeys.insightStats, {
        'insights': 2,
        'highPriority': 1,
        'analyzed': 35,
      });
      await PageCache.write(CacheKeys.insightTasks, [
        {
          'id': 401,
          'title': '周五前完成 M4-2b 真机截图验收',
          'itemType': 'TASK',
          'groupName': 'NeverMiss 核心群',
          'platformType': 'feishu',
          'importancePercentage': 92,
          'msgCount': 5,
          'aiReasoning': '多位成员在群内确认本周交付节点。',
          'tag': '重要,里程碑',
        },
      ]);
    });

    testWidgets('洞察卡移除冗余底部标记处理按钮与 NmInfoCard，详情抽屉提供兜底入口',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: InsightsPage(client: NmClient()),
        ),
      );
      await tester.pump();

      expect(find.byType(NmInfoCard), findsNothing);
      expect(find.text('智能过滤已开启'), findsNothing);
      expect(find.text('分析依据'), findsOneWidget);
      expect(find.text('查看原文'), findsOneWidget);
      // 仅剩左滑 NmSwipeAction 内的一处「标记处理」，不再有卡片底部重复按钮
      expect(find.text('标记处理'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);

      // 详情抽屉头部提供兜底「标记处理」操作
      var archived = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => InsightDetailSheet.show(
                  context,
                  client: NmClient(),
                  insight: ExtractedItem.fromJson(const {
                    'id': 401,
                    'title': '测试洞察',
                    'groupName': 'NeverMiss 核心群',
                  }),
                  onArchive: () async {
                    archived = true;
                    return true;
                  },
                ),
                child: const Text('打开场景还原'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开场景还原'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      expect(find.text('标记处理'), findsOneWidget);
      await tester.tap(find.text('标记处理'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(archived, isTrue);

      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 16));
    });
  });

  group('LoginPage', () {
    testWidgets('登录页在 390/320 屏渲染无溢出异常', (tester) async {
      for (final size in const [Size(390, 844), Size(320, 640)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            theme: NmTheme.light(),
            home: LoginPage(client: NmClient(), onLoggedIn: () {}),
          ),
        );
        await tester.pump();

        expect(find.text('NeverMiss'), findsOneWidget);
        expect(find.text('手机号登录'), findsOneWidget);
        expect(find.text('开源自托管'), findsOneWidget);
        expect(find.text('进入工作台'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.binding.setSurfaceSize(null);
    });
  });
}
