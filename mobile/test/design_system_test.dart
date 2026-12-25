import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/core/page_cache.dart';
import 'package:nevermiss_mobile/features/home/home_page.dart';
import 'package:nevermiss_mobile/ui/nm_tokens.dart';
import 'package:nevermiss_mobile/ui/nm_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// M4-1 设计系统守门测试。
///
/// 固定全局主题扩展（浅色默认 + 暗黑预留）、间距/字阶基础规范、共用组件
/// （NmPageHeader / NmSectionHeader / NmBadge）以及首页样板在标准屏与窄屏下的
/// 零异常渲染契约，防止后续逐页迁移时退化或漂移。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NmTheme 与 NmColors 语义扩展', () {
    test('浅色与暗黑主题均挂载 NmColors 扩展且主色收敛', () {
      final light = NmTheme.light();
      final dark = NmTheme.dark();

      expect(light.useMaterial3, isTrue);
      expect(light.colorScheme.primary, NmTokens.primary);
      expect(light.scaffoldBackgroundColor, NmColors.light.surfaceCanvas);
      expect(light.extension<NmColors>(), same(NmColors.light));

      expect(dark.brightness, Brightness.dark);
      expect(dark.scaffoldBackgroundColor, NmColors.dark.surfaceCanvas);
      expect(dark.extension<NmColors>(), same(NmColors.dark));
    });

    test('NmColors 支持 copyWith 与 lerp 平滑过渡', () {
      final custom = NmColors.light.copyWith(brand: NmTokens.indigo600);
      expect(custom.brand, NmTokens.indigo600);
      expect(custom.surfaceCanvas, NmColors.light.surfaceCanvas);

      final mid = NmColors.light.lerp(NmColors.dark, 0.5);
      expect(mid.surfaceCanvas, isNot(NmColors.light.surfaceCanvas));
      expect(mid.surfaceCanvas, isNot(NmColors.dark.surfaceCanvas));
    });

    test('NmSpace 严格遵循 4pt 单调刻度且指标字阶强制等宽数字', () {
      const scale = [
        NmSpace.xxs,
        NmSpace.xs,
        NmSpace.sm,
        NmSpace.md,
        NmSpace.lg,
        NmSpace.xl,
        NmSpace.xxl,
      ];
      for (var i = 0; i < scale.length; i++) {
        expect(scale[i] % 4, 0, reason: '${scale[i]} 应为 4pt 网格倍数');
        if (i > 0) {
          expect(scale[i], greaterThan(scale[i - 1]));
        }
      }
      expect(
        NmTextStyles.displayMetric.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(
        NmTextStyles.metric.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });
  });

  group('六页共用组件契约', () {
    testWidgets('NmPageHeader 在 320px 窄屏渲染标题、副标题与右侧徽章不溢出', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: const NmPage(
            child: NmPageHeader(
              title: '每日简报',
              subtitle: '2026年12月25日 星期五',
              trailing: NmBadge(label: '12月25日', tone: NmBadgeTone.brand),
            ),
          ),
        ),
      );
      await tester.pump();

      final titleWidget = tester.widget<Text>(find.text('每日简报'));
      expect(titleWidget.style?.fontSize, NmTokens.headerTitleSize);
      expect(titleWidget.style?.fontWeight, NmTokens.headerTitleWeight);
      expect(find.text('2026年12月25日 星期五'), findsOneWidget);
      expect(find.text('12月25日'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('NmBadge 五种语义色调与紧凑态均正常渲染', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: const Scaffold(
            body: Wrap(
              spacing: 8,
              children: [
                NmBadge(label: '中性', tone: NmBadgeTone.neutral),
                NmBadge(label: '品牌', tone: NmBadgeTone.brand, showDot: true),
                NmBadge(label: '紧急', tone: NmBadgeTone.danger, compact: true),
                NmBadge(
                  label: '临期',
                  tone: NmBadgeTone.warning,
                  icon: Icons.schedule,
                  compact: true,
                ),
                NmBadge(label: '健康', tone: NmBadgeTone.success),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      for (final label in const ['中性', '品牌', '紧急', '临期', '健康']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('M4-1 首页样板渲染契约', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await PageCache.write(CacheKeys.homeSummary, {
        'summaryDate': '2026-12-25',
        'today': true,
        'status': 2,
        'statusText': '已生成',
        'summaryText': '今天研发与产品群共推进 3 项关键节点，需重点关注接口联调与发版时间窗口。',
      });
      await PageCache.write(CacheKeys.homeTasks, [
        {
          'id': 101,
          'title': '确认 M4-1 前端设计系统定稿方向',
          'itemType': 'TASK',
          'priority': 'P0',
          'urgent': true,
          'expired': false,
          'groupName': 'NeverMiss 核心群',
          'platformType': 'feishu',
          'owners': ['池鱼', '流萤'],
          'fileCount': 2,
        },
      ]);
      await PageCache.write(CacheKeys.homeFiles, [
        {
          'name': 'NeverMiss-M4-设计系统评审稿.pdf',
          'size': '2.4 MB',
          'groupName': 'NeverMiss 核心群',
          'uploadTime': '2026-12-25 10:30:00',
        },
      ]);
      await PageCache.write(CacheKeys.homeSchedule, <Map<String, dynamic>>[]);
    });

    testWidgets('首页样板复用 NmPageHeader/NmSectionHeader 且核心区块零异常渲染', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: HomePage(client: NmClient()),
        ),
      );
      await tester.pump();

      expect(find.byType(NmPageHeader), findsOneWidget);
      expect(find.byType(NmSectionHeader), findsNWidgets(3));
      expect(find.byType(NmInfoCard), findsOneWidget);
      expect(find.text('每日简报'), findsOneWidget);
      expect(find.text('TODAY / WORKSPACE'), findsOneWidget);
      expect(find.text('AI 每日总结'), findsOneWidget);
      expect(find.text('今日关键任务'), findsOneWidget);
      expect(find.text('工作日程表'), findsOneWidget);
      expect(find.text('今日收集的文件'), findsOneWidget);
      expect(find.text('AI 智能驱动'), findsOneWidget);
      expect(find.text('确认 M4-1 前端设计系统定稿方向'), findsOneWidget);
      expect(find.text('NeverMiss-M4-设计系统评审稿.pdf'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 让测试环境里在途 Dio 请求超时收尾，避免遗留定时器触发断言。
      await tester.pump(const Duration(seconds: 16));
    });

    testWidgets('首页样板在 320px 窄屏渲染无溢出异常', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: HomePage(client: NmClient()),
        ),
      );
      await tester.pump();

      expect(find.text('每日简报'), findsOneWidget);
      expect(find.text('TODAY / WORKSPACE'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pump(const Duration(seconds: 16));
    });
  });
}
