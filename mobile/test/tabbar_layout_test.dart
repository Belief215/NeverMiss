import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/main.dart';
import 'package:nevermiss_mobile/ui/nm_tokens.dart';

/// 回归：底部导航栏必须**贴底**且只有一行的厚度。
///
/// 真实发生过的缺陷：`TabBar` 里包了一个裸 `Center`。在
/// `Scaffold.bottomNavigationBar` 的宽松高度约束下，`Center` 会撑满可用
/// 高度，于是底栏占满整屏、图标被垂直居中——真机表现为"导航栏跑到屏幕
/// 中间、上下都是白底"。
///
/// 为什么此前没发现：断言只检查"文字存在"，而文字确实存在，只是位置错了。
/// **渲染成功不等于布局正确**，所以这里断言几何。
///
/// 本测试直接实例化**真实的 `TabBar`**（而非复刻件），否则改了真实代码
/// 测试却仍通过，就失去了回归价值。
void main() {
  const specs = <TabSpec>[
    TabSpec('home', '首页', Icons.home_outlined, NmTokens.blue600),
    TabSpec('insights', 'AI洞察', Icons.auto_awesome_outlined, NmTokens.purple600),
    TabSpec('history', '历史', Icons.history, NmTokens.indigo600),
    TabSpec('groups', '群聊', Icons.groups_outlined, NmTokens.green600),
    TabSpec('assistant', '助理', Icons.chat_bubble_outline, NmTokens.orange600),
    TabSpec('settings', '设置', Icons.settings_outlined, NmTokens.gray700),
  ];

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: const SizedBox.expand(),
          bottomNavigationBar: NmTabBar(
            specs: specs,
            index: 0,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('底栏贴底、厚度合理、不占满屏幕', (tester) async {
    const h = 800.0;
    await tester.binding.setSurfaceSize(const Size(400, h));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pump(tester);

    final bar = find.byKey(const ValueKey('nm-tabbar'));
    expect(bar, findsOneWidget);

    final rect = tester.getRect(bar);
    expect((h - rect.bottom).abs() <= 40, isTrue,
        reason: '底栏必须贴底：bottom=${rect.bottom}, 屏幕高=$h');
    expect(rect.height < h / 5, isTrue,
        reason: '底栏不应撑满屏幕：高度=${rect.height}, 屏幕高=$h');
    expect(rect.center.dy > h / 2, isTrue,
        reason: '底栏中心必须在下半屏：center.dy=${rect.center.dy}');
  });

  testWidgets('六个导航项都落在底栏范围内', (tester) async {
    const h = 800.0;
    await tester.binding.setSurfaceSize(const Size(400, h));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pump(tester);

    final barRect = tester.getRect(find.byKey(const ValueKey('nm-tabbar')));
    for (final s in specs) {
      final f = find.text(s.label);
      expect(f, findsOneWidget, reason: '${s.label} 应存在');
      final r = tester.getRect(f);
      expect(
        r.top >= barRect.top - 1 && r.bottom <= barRect.bottom + 1,
        isTrue,
        reason: '${s.label} 必须在底栏内（${r.top}..${r.bottom} vs '
            '${barRect.top}..${barRect.bottom}）',
      );
    }
  });

  testWidgets('窄屏同样贴底', (tester) async {
    const h = 640.0;
    await tester.binding.setSurfaceSize(const Size(320, h));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pump(tester);

    final rect = tester.getRect(find.byKey(const ValueKey('nm-tabbar')));
    expect((h - rect.bottom).abs() <= 40, isTrue,
        reason: '窄屏必须贴底：bottom=${rect.bottom}');
    expect(rect.height < h / 5, isTrue, reason: '高度=${rect.height}');
  });
}
