import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/ui/nm_tokens.dart';
import 'package:nevermiss_mobile/ui/nm_widgets.dart';

/// 页面说明卡在三处共用（首页 / 洞察页 / 设置页）。
///
/// H5 里它们共用同一个渐变 token（`--nm-gradient-info-soft`），
/// 只是图标与强调色不同。抽成 [NmInfoCard] 后，"样式同步"成为结构性保证，
/// 而不是三份各自维护、日后互相漂移。
///
/// 本测试断言组件的**可见行为**：渐变底、图标色可定制、文案完整。
void main() {
  Future<void> pump(
    WidgetTester tester, {
    required IconData icon,
    required Color accent,
    required String title,
    required String description,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NmInfoCard(
            icon: icon,
            accent: accent,
            title: title,
            description: description,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('渲染标题与描述', (tester) async {
    await pump(
      tester,
      icon: Icons.lock_outline,
      accent: NmTokens.orange600,
      title: '你的数据，由你决定',
      description: '来源开关控制当前账号可查看的内容。',
    );
    expect(find.text('你的数据，由你决定'), findsOneWidget);
    expect(find.text('来源开关控制当前账号可查看的内容。'), findsOneWidget);
  });

  testWidgets('使用蓝色系渐变底（三处一致）', (tester) async {
    await pump(
      tester,
      icon: Icons.auto_awesome,
      accent: NmTokens.blue600,
      title: 't',
      description: 'd',
    );

    final container = tester.widget<Container>(
      find.descendant(of: find.byType(NmInfoCard), matching: find.byType(Container)).first,
    );
    final decoration = container.decoration! as BoxDecoration;
    final gradient = decoration.gradient! as LinearGradient;
    expect(gradient.colors.first, NmTokens.blue50,
        reason: '渐变起点应为 blue-50，与 H5 的 gradient-info-soft 一致');
    expect(gradient.colors.last, NmTokens.bgCard);
  });

  testWidgets('强调色可定制（三处图标色不同）', (tester) async {
    for (final accent in [NmTokens.blue600, NmTokens.purple600, NmTokens.orange600]) {
      await pump(
        tester,
        icon: Icons.auto_awesome,
        accent: accent,
        title: 't',
        description: 'd',
      );
      final icon = tester.widget<Icon>(find.byType(Icon).first);
      expect(icon.color, accent);
    }
  });

  testWidgets('圆角与边框一致（无阴影，与 H5 一致）', (tester) async {
    await pump(
      tester,
      icon: Icons.auto_awesome,
      accent: NmTokens.blue600,
      title: 't',
      description: 'd',
    );
    final container = tester.widget<Container>(
      find.descendant(of: find.byType(NmInfoCard), matching: find.byType(Container)).first,
    );
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.borderRadius, BorderRadius.circular(NmTokens.radiusLg));
    expect(decoration.border, isNotNull, reason: 'H5 有 1px 细边框');
    expect(decoration.boxShadow, isNull, reason: 'H5 的说明卡没有阴影');
  });
}
