import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/features/settings/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 设置页结构契约。对应 H5 `AISettings.vue`。
///
/// 重点固定两件事：
/// 1. **英文 eyebrow 不迁移**——维护者明确要求去掉
///    `CONTROL CENTER` / `YOUR WORKSPACE` / `AI DISPLAY` / `BOUNDARIES`；
///    它们是装饰性文字，没有信息量。断言它们不出现在界面上。
/// 2. 必须保留的中文说明与危险操作入口。
void main() {
  /// 挂载设置页并**等待网络请求结束**。
  ///
  /// 设置页在 `initState` 里请求来源统计，测试环境会留下未完成的 Dio 定时器，
  /// 若不在收尾前清空，框架会以 "A Timer is still pending" 判失败——
  /// 那是环境噪声，与界面结构无关。这里显式推进到请求超时/失败之后再断言。
  Future<void> pumpSettings(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(client: NmClient(), onLoggedOut: () {}),
      ),
    );
    // 先渲染首帧（页面结构此时已完整）。
    await tester.pump();
    // 再让在途请求失败并收尾，避免遗留定时器。
    await tester.pump(const Duration(seconds: 12));
  }

  group('英文 eyebrow 不迁移', () {
    const eyebrows = ['CONTROL CENTER', 'YOUR WORKSPACE', 'AI DISPLAY', 'BOUNDARIES'];

    testWidgets('四处英文小标签都不出现', (tester) async {
      await pumpSettings(tester);
      for (final label in eyebrows) {
        expect(find.text(label), findsNothing,
            reason: '「$label」是装饰性英文标签，按维护者要求不迁移');
      }
    });

    testWidgets('不出现全大写的英文单词块（防止换个写法再加回来）', (tester) async {
      await pumpSettings(tester);
      // 扫描所有可见文本，找出"全大写且含空格的英文"。
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .where((t) => t.isNotEmpty);
      final upperEnglish = texts.where(
        (t) => RegExp(r'^[A-Z][A-Z ]{3,}$').hasMatch(t.trim()),
      );
      expect(upperEnglish, isEmpty,
          reason: '不应存在全大写英文标签，实际: ${upperEnglish.toList()}');
    });
  });

  group('核心内容存在', () {
    testWidgets('页头标题与简洁无废话副标题', (tester) async {
      await pumpSettings(tester);
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('把 NeverMiss 调整成你的工作节奏'), findsNothing);
    });

    testWidgets('通用与外观及 AI 阅读偏好的可配置项', (tester) async {
      await pumpSettings(tester);
      expect(find.text('通用与外观'), findsOneWidget);
      expect(find.text('外观主题'), findsOneWidget);
      expect(find.text('默认启动页'), findsOneWidget);
      expect(find.text('AI 阅读偏好'), findsOneWidget);
      expect(find.text('回答时展开思考过程'), findsOneWidget);
      expect(find.text('洞察分析默认展开'), findsOneWidget);
      expect(find.text('首页每日总结默认展开'), findsOneWidget);
      expect(find.byType(Switch), findsNWidgets(3));
    });

    testWidgets('服务器与存储、数据边界入口精简准确，移除冗余群聊跳转', (tester) async {
      await pumpSettings(tester);
      expect(find.text('服务器与存储'), findsOneWidget);
      expect(find.text('服务器地址'), findsOneWidget);
      expect(find.text('文件保存位置'), findsOneWidget);
      expect(find.text('清理本地缓存'), findsOneWidget);
      expect(find.text('数据边界'), findsOneWidget);
      expect(find.text('数据使用说明'), findsOneWidget);
      expect(find.text('管理数据来源'), findsNothing);
    });

    testWidgets('账号信息与退出入口收拢于「账号」分组，无顶部大卡片与冗余角色文案', (tester) async {
      await pumpSettings(tester);
      expect(find.text('账号'), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-account-card')), findsOneWidget);
      expect(find.text('退出当前账号'), findsOneWidget);
      expect(find.text('Owner'), findsNothing);
      expect(find.text('账号信息仅用于识别你的工作区'), findsNothing);
      expect(find.text('你的数据，由你决定'), findsNothing);
    });
  });
}
