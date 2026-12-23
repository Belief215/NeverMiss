import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/features/insights/insights_page.dart';
import 'package:nevermiss_mobile/features/insights/nm_insight_widgets.dart';

/// 数字跳动动画。对应 H5 `AIInsightsCenter.vue` 的 `animateStats`：
/// 1000ms、30 帧，**从 0 爬到目标值**。
void main() {
  String textOf(WidgetTester tester) =>
      (tester.widget<Text>(find.byType(Text))).data ?? '';

  testWidgets('首次加载从 0 开始爬升，不直接显示目标值', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: NmAnimatedNumber(value: 42))),
    );
    await tester.pump();

    // 起始点：H5 从 0 开始，因此刚挂载时不应立刻是 42。
    final first = int.parse(textOf(tester));
    expect(first, lessThan(42),
        reason: '首次加载必须从 0 起步；若直接是 42 说明没有跳动');

    // 中途应处于 0 与 42 之间。
    await tester.pump(const Duration(milliseconds: 500));
    final mid = int.parse(textOf(tester));
    expect(mid, greaterThanOrEqualTo(first));
    expect(mid, lessThanOrEqualTo(42));

    // 结束必须精确落在目标值。
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(int.parse(textOf(tester)), 42, reason: '结束必须精确等于目标值');
  });

  testWidgets('值变化时从当前值过渡到新值（不闪回 0）', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: NmAnimatedNumber(value: 10))),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(int.parse(textOf(tester)), 10);

    // 变成 50：应从 10 附近开始，而不是跳回 0。
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: NmAnimatedNumber(value: 50))),
    );
    await tester.pump();
    final after = int.parse(textOf(tester));
    expect(after, greaterThanOrEqualTo(10),
        reason: '应保留上一个值作为起点，避免闪回 0');

    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(int.parse(textOf(tester)), 50);
  });

  testWidgets('0 → 0 不产生无谓动画', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: NmAnimatedNumber(value: 0))),
    );
    await tester.pump();
    expect(textOf(tester), '0');
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(textOf(tester), '0');
  });

  testWidgets('信号板指标行使用数字跳动（而非静态文本）', (tester) async {
    // 回归：此前只有左侧大数字有动画，右侧「高优先级 / 已分析消息」是静态
    // 文本——真机上表现为"数字不跳"。这里断言指标行内部确实由
    // NmAnimatedNumber 渲染。
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: NmStatRow(label: '已分析消息', value: 8, placeholder: '—'),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(NmAnimatedNumber), findsOneWidget,
        reason: '指标行必须使用 NmAnimatedNumber，否则数字不会跳');

    // 8 应从 0 爬升。
    final first = int.parse(
      (tester.widget<Text>(find.byType(Text).last)).data ?? '0',
    );
    expect(first, lessThan(8), reason: '起始应小于目标值 8');

    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(
      (tester.widget<Text>(find.byType(Text).last)).data,
      '8',
      reason: '结束必须精确为 8',
    );
  });

  testWidgets('指标不可用时显示占位符、不做动画', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: NmStatRow(label: '高优先级', value: null, placeholder: '—'),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('—'), findsOneWidget);
    expect(find.byType(NmAnimatedNumber), findsNothing,
        reason: '无数据时不应产生动画');
  });

  testWidgets('动画时长约 1000ms（H5 一致）', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: NmAnimatedNumber(value: 100))),
    );
    await tester.pump();
    // 900ms 时仍在爬升。
    await tester.pump(const Duration(milliseconds: 900));
    expect(int.parse(textOf(tester)), lessThan(100));
    // 1100ms 后应已到位。
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(int.parse(textOf(tester)), 100);
  });
}
