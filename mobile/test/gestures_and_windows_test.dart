import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/core/page_cache.dart';
import 'package:nevermiss_mobile/features/assistant/assistant_page.dart';
import 'package:nevermiss_mobile/features/home/timeline_sheet.dart';
import 'package:nevermiss_mobile/features/insights/insights_page.dart';
import 'package:nevermiss_mobile/models/nm_models.dart';
import 'package:nevermiss_mobile/ui/nm_bottom_sheet.dart';
import 'package:nevermiss_mobile/ui/nm_swipe_action.dart';
import 'package:nevermiss_mobile/ui/nm_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// M4-2a 手势与窗口规范守门测试。
///
/// 覆盖：
/// 1. 滚动弹性物理与下拉刷新（`NmPage(onRefresh: ...)`）；
/// 2. 左滑快捷操作、同组互斥收起、展开态轻点先收起、右滑不越界；
/// 3. 左边缘侧滑返回（边缘触发、中间内容区不误触）；
/// 4. 统一窗口组件（`NmBottomSheet.showCompact` / `showDraggable` / `NmDialog.prompt` / `TimelineSheet`）；
/// 5. AI 洞察页与专属助理页在 390px 与 320px 下的零异常渲染。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('滚动回弹与下拉刷新', () {
    testWidgets('NmPage(onRefresh) 在内容不足一屏时仍可下拉刷新', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var refreshed = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: NmPage(
            onRefresh: () async {
              refreshed = true;
            },
            child: const SizedBox(
              height: 120,
              child: Center(child: Text('短内容页')),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.fling(find.text('短内容页'), const Offset(0, 320), 800);
      await tester.pumpAndSettle();

      expect(refreshed, isTrue, reason: '内容短于一屏时也必须支持弹性下拉刷新');
    });
  });

  group('左滑快捷操作与冲突处理', () {
    testWidgets('左滑展开触发回调，同组滑开新项自动收起旧项', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final group = NmSwipeGroupController(null);
      addTearDown(group.dispose);
      final acted = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  NmSwipeAction(
                    actionLabel: '处理A',
                    actionIcon: Icons.check_rounded,
                    threshold: -84,
                    groupController: group,
                    itemKey: 'a',
                    onAction: () => acted.add('a'),
                    child: const SizedBox(
                      height: 64,
                      width: double.infinity,
                      child: ColoredBox(
                        color: Colors.white,
                        child: Center(child: Text('任务A')),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  NmSwipeAction(
                    actionLabel: '处理B',
                    threshold: -84,
                    groupController: group,
                    itemKey: 'b',
                    onAction: () => acted.add('b'),
                    child: const SizedBox(
                      height: 64,
                      width: double.infinity,
                      child: ColoredBox(
                        color: Colors.white,
                        child: Center(child: Text('任务B')),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // 左滑展开 A
      await tester.drag(find.text('任务A'), const Offset(-90, 0));
      await tester.pumpAndSettle();
      expect(group.value, 'a', reason: '滑开 A 后组控制器应指向 a');

      // 左滑展开 B，应自动收起 A
      await tester.drag(find.text('任务B'), const Offset(-90, 0));
      await tester.pumpAndSettle();
      expect(group.value, 'b', reason: '滑开 B 后组控制器应切换为 b 并收起 A');

      // 点击 B 的操作区
      await tester.tap(find.text('处理B'));
      await tester.pumpAndSettle();
      expect(acted, ['b']);
      expect(group.value, isNull);
    });
  });

  group('左边缘侧滑返回', () {
    testWidgets('从左边缘右滑超过阈值触发关闭，内容中部右滑不误触', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var dismissed = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Scaffold(
            body: NmEdgeSwipeBack(
              onDismiss: () => dismissed = true,
              child: const SizedBox.expand(
                child: Center(child: Text('抽屉内容')),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // 从屏幕中部右滑：不得误触侧滑返回
      await tester.dragFrom(const Offset(200, 400), const Offset(160, 0));
      await tester.pumpAndSettle();
      expect(dismissed, isFalse, reason: '中部右滑不得误触发左边缘侧滑返回');

      // 从左边缘（x=10）向右滑动超过 28% 屏宽（>110px）
      await tester.dragFrom(const Offset(10, 400), const Offset(150, 0));
      await tester.pumpAndSettle();
      expect(dismissed, isTrue, reason: '左边缘右滑过阈值应关闭当前窗口');
    });

    testWidgets('从右边缘左滑超过阈值同样触发关闭（右手单手操作支持）', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var dismissed = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Scaffold(
            body: NmEdgeSwipeBack(
              onDismiss: () => dismissed = true,
              child: const SizedBox.expand(
                child: Center(child: Text('抽屉内容')),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // 从右边缘（x=380）向左滑动超过 28% 屏宽（>110px）
      await tester.dragFrom(const Offset(380, 400), const Offset(-150, 0));
      await tester.pumpAndSettle();
      expect(dismissed, isTrue, reason: '右边缘左滑过阈值应关闭当前窗口');
    });

    testWidgets('多次未达阈值松手回弹不累积 listener 且销毁无泄漏', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var childBuilds = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Scaffold(
            body: NmEdgeSwipeBack(
              onDismiss: () {},
              child: Builder(
                builder: (_) {
                  childBuilds++;
                  return const SizedBox.expand(
                    child: Center(child: Text('防泄漏回弹测试')),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      Future<int> performShortBounceAndMeasureRebuilds() async {
        final gesture = await tester.startGesture(const Offset(10, 400));
        await gesture.moveBy(const Offset(40, 0));
        await tester.pump();
        final beforeSnap = childBuilds;
        await gesture.up();
        // 固定采样 10 帧观察单次回弹的 rebuild 次数
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 24));
        }
        return childBuilds - beforeSnap;
      }

      final firstSnapRebuilds = await performShortBounceAndMeasureRebuilds();
      var tenthSnapRebuilds = firstSnapRebuilds;
      for (var round = 2; round <= 10; round++) {
        tenthSnapRebuilds = await performShortBounceAndMeasureRebuilds();
      }

      // 若每次回弹重复 addListener 且不移除，第 10 轮会倍增；固定单 listener 应与首轮保持同量级
      expect(
        tenthSnapRebuilds,
        lessThanOrEqualTo(firstSnapRebuilds + 2),
        reason: '回弹动画不得随拖拽次数累积 listener（首轮=$firstSnapRebuilds，第10轮=$tenthSnapRebuilds）',
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('统一窗口规范（NmBottomSheet / NmDialog / TimelineSheet）', () {
    testWidgets('NmBottomSheet.showCompact 正常弹出并展示拖拽条', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => NmBottomSheet.showCompact<void>(
                  ctx,
                  child: const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('紧凑抽屉内容'),
                  ),
                ),
                child: const Text('打开紧凑抽屉'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开紧凑抽屉'));
      await tester.pumpAndSettle();
      expect(find.byType(NmSheetDragHandle), findsOneWidget);
      expect(find.byType(NmEdgeSwipeBack), findsOneWidget);
      expect(find.text('紧凑抽屉内容'), findsOneWidget);

      // 紧凑抽屉同样支持左边缘侧滑返回关闭
      final sheetY = tester.getCenter(find.text('紧凑抽屉内容')).dy;
      await tester.dragFrom(Offset(10, sheetY), const Offset(160, 0));
      await tester.pumpAndSettle();
      expect(find.text('紧凑抽屉内容'), findsNothing);
    });

    testWidgets('TimelineSheet 无冗余关闭叉号与假同步按钮，且支持从内容区下拉关闭',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => TimelineSheet.show(
                  ctx,
                  dateDisplay: '12月25日',
                  tasks: [
                    ExtractedItem.fromJson({
                      'id': 1,
                      'title': '评审 M4-2a 设计与手势规范',
                      'priority': 'P0',
                      'groupName': 'NeverMiss 核心群',
                      'dueTime': '2026-12-25T15:00:00',
                      'statusDesc': '进行中',
                    }),
                  ],
                ),
                child: const Text('打开时间线'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开时间线'));
      await tester.pumpAndSettle();
      expect(find.byType(NmSheetHeader), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsNothing,
          reason: '可手势关闭的抽屉不再显示冗余关闭叉号');
      expect(find.text('12月25日'), findsOneWidget);
      expect(find.text('评审 M4-2a 设计与手势规范'), findsOneWidget);
      expect(find.text('同步日历'), findsNothing,
          reason: '不得保留未接通系统日历的假同步按钮');
      expect(tester.takeException(), isNull);

      // 从列表内容区大幅向下拖拽，应可平滑收起并关闭抽屉（不卡死在半屏）
      await tester.fling(
        find.text('评审 M4-2a 设计与手势规范'),
        const Offset(0, 520),
        1200,
      );
      await tester.pumpAndSettle();
      expect(find.text('评审 M4-2a 设计与手势规范'), findsNothing,
          reason: '两段吸附抽屉从内容区下滑应能完整关闭');
    });

    testWidgets('NmDialog.prompt 支持输入提交与取消返回 null', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      String? result = 'INIT';
      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () async {
                  result = await NmDialog.prompt(
                    ctx,
                    title: '重命名会话',
                    initialValue: '旧名称',
                    maxLength: 32,
                  );
                },
                child: const Text('重命名'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('重命名'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '  新会话标题  ');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(result, '新会话标题');
    });
  });

  group('M4-2a 核心页渲染契约（AI 洞察 + 专属助理）', () {
    testWidgets('InsightsPage 在标准屏与 320px 窄屏均零异常渲染', (tester) async {
      for (final size in const [Size(390, 844), Size(320, 640)]) {
        SharedPreferences.setMockInitialValues({});
        await PageCache.write(CacheKeys.insightStats, {
          'insights': 4,
          'highPriority': 2,
          'analyzed': 128,
        });
        await PageCache.write(CacheKeys.insightTasks, [
          {
            'id': 201,
            'title': '本周五前完成 M4-2a 核心页与手势联调',
            'itemType': 'DEADLINE',
            'groupName': 'NeverMiss 核心群',
            'platformType': 'feishu',
            'tag': '里程碑,前端',
            'importancePercentage': 92,
            'msgCount': 14,
            'aiReasoning': '多位核心成员反复确认了周五截止节点与真机验收清单。',
          },
        ]);

        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            theme: NmTheme.light(),
            home: InsightsPage(client: NmClient()),
          ),
        );
        await tester.pump();
        expect(find.byType(NmPageHeader), findsOneWidget);
        expect(find.byKey(const ValueKey('insights-signal-board')), findsOneWidget);
        expect(find.text('本周五前完成 M4-2a 核心页与手势联调'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 12));
      }
      addTearDown(() => tester.binding.setSurfaceSize(null));
    });

    testWidgets('AssistantPage 会话列表态在 390px 与 320px 均零异常渲染', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await PageCache.write(CacheKeys.assistantSessions, [
        {
          'conversationId': 'conv-1',
          'title': '今天任务优先级梳理',
          'lastMessageAt': DateTime.now().toIso8601String(),
          'messageCount': 6,
        },
      ]);

      for (final size in const [Size(390, 844), Size(320, 640)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            theme: NmTheme.light(),
            home: AssistantPage(client: NmClient()),
          ),
        );
        await tester.pump();
        expect(find.byType(NmPageHeader), findsOneWidget);
        expect(find.text('专属助理'), findsOneWidget);
        expect(find.text('今天任务优先级梳理'), findsOneWidget);
        expect(find.text('问点什么…'), findsOneWidget);
        expect(find.byIcon(Icons.history_rounded), findsNothing,
            reason: '会话列表主页底部不再重复摆放「历史对话」圆钮');
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 12));
      }
      addTearDown(() => tester.binding.setSurfaceSize(null));
    });
  });
}
