import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/ui/nm_motion.dart';

/// 回归：切 tab 必须**重建页面**，使页面内动画（数字跳动等）从头开始。
///
/// 真实缺陷（维护者发现）：只有"快速进 App 后立即切到洞察页"才看得到数字
/// 跳动；稍等再切就没有。根因是主壳层原先用 `IndexedStack`——它在 App 启动时
/// 就构建全部页面，页面里的 `AnimationController` 随即在**用户看不到的时候**
/// 跑完，切过去只剩终值。
///
/// **本测试的判别力来源**：直接对比两种壳层下"隐藏页动画是否推进"。这是该
/// 缺陷的**唯一可靠判据**——只断言"最终值正确"永远会通过，因为动画确实执行过，
/// 只是时机不对。
///
/// 注意：必须先 `skipOffstage: false` 才能观察到 `IndexedStack` 的隐藏页，
/// 否则查不到节点，测试会退化成无效断言。
void main() {
  /// 读取数字当前值（含 offstage 节点）。
  String? value(WidgetTester tester) {
    final f = find.descendant(
      of: find.byType(NmAnimatedNumber, skipOffstage: false),
      matching: find.byType(Text, skipOffstage: false),
      skipOffstage: false,
    );
    if (f.evaluate().isEmpty) return null;
    return tester.widget<Text>(f.first).data;
  }

  Widget indexedStackHost() => const MaterialApp(
        home: IndexedStack(
          index: 0,
          children: [Text('current'), NmAnimatedNumber(value: 8)],
        ),
      );

  Widget vIfHost({required int index}) => MaterialApp(
        home: index == 0
            ? const Text('current')
            : const NmAnimatedNumber(value: 8),
      );

  testWidgets('反例记录：IndexedStack 会让不可见页的动画后台跑完', (tester) async {
    // 这条不是"期望行为"，而是把根因固定下来：它证明为什么不能用
    // IndexedStack——隐藏页从挂载起就在推进动画。
    await tester.pumpWidget(indexedStackHost());
    await tester.pump();
    expect(value(tester), '0', reason: '刚挂载时为 0');

    await tester.pump(const Duration(milliseconds: 400));
    final mid = int.parse(value(tester)!);
    expect(mid, greaterThan(0),
        reason: 'IndexedStack 下隐藏页动画确实会推进——这正是"数字不跳"的根因');
  });

  testWidgets('期望行为：v-if 语义下，未进入时不存在该组件', (tester) async {
    await tester.pumpWidget(vIfHost(index: 0));
    await tester.pump(const Duration(seconds: 5));

    expect(find.byType(NmAnimatedNumber, skipOffstage: false), findsNothing,
        reason: '未切到该页时它根本不该存在，动画自然无从"提前跑完"');
  });

  testWidgets('期望行为：切入时组件才挂载，并从 0 开始跳动', (tester) async {
    await tester.pumpWidget(vIfHost(index: 0));
    await tester.pump(const Duration(seconds: 5));

    // 用户切页。
    await tester.pumpWidget(vIfHost(index: 1));
    await tester.pump();

    expect(value(tester), '0', reason: '刚进入应为起始值 0');
    await tester.pump(const Duration(milliseconds: 400));
    expect(int.parse(value(tester)!), greaterThan(0), reason: '开始爬升');
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(value(tester), '8', reason: '最终到达目标值');
  });

  testWidgets('期望行为：切走再切回，每次都从头跳', (tester) async {
    await tester.pumpWidget(vIfHost(index: 1));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(value(tester), '8');

    await tester.pumpWidget(vIfHost(index: 0));
    await tester.pump();
    expect(find.byType(NmAnimatedNumber, skipOffstage: false), findsNothing);

    await tester.pumpWidget(vIfHost(index: 1));
    await tester.pump();
    expect(value(tester), '0', reason: '切回后必须从 0 重播，而不是停在 8');
  });
}
