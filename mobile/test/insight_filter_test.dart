import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/features/insights/nm_insight_widgets.dart';
import 'package:nevermiss_mobile/ui/nm_tokens.dart';

/// 洞察筛选条（分段控件）。这是对 H5 横向滚动 chip 的**刻意替换**：
/// H5 的 6 个 chip 在 480px 内容宽下必然溢出，末尾的「紧急」在小屏上
/// 根本看不到。分段控件改为等宽一行，保证所有选项始终可见。
///
/// 这些断言把"所有选项可见且不溢出"变成可测事实，而不是靠肉眼看。
void main() {
  const options = <String, String>{
    'ALL': '全部',
    'DEADLINE': '截止日期',
    'TASK': '任务',
    'SCHEDULE': '日程',
    'FILE': '交付物',
    'URGENT': '紧急',
  };

  Future<void> pump(
    WidgetTester tester, {
    required double width,
    required String active,
    ValueChanged<String>? onChanged,
  }) async {
    await tester.binding.setSurfaceSize(Size(width, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: NmSegmentedFilter(
              options: options,
              active: active,
              accent: NmTokens.purple600,
              onChanged: onChanged ?? (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('六个选项全部渲染且都落在容器内（无溢出）', (tester) async {
    const w = 390.0;
    await pump(tester, width: w, active: 'ALL');

    final track = find.byType(NmSegmentedFilter);
    final trackRect = tester.getRect(track);

    for (final label in options.values) {
      final f = find.text(label);
      expect(f, findsOneWidget, reason: '$label 必须存在（不能被滚动隐藏）');
      final r = tester.getRect(f);
      expect(
        r.left >= trackRect.left - 1 && r.right <= trackRect.right + 1,
        isTrue,
        reason: '$label 必须完整落在筛选条内：${r.left}..${r.right} vs '
            '${trackRect.left}..${trackRect.right}',
      );
    }
  });

  testWidgets('窄屏（320px）下也不溢出', (tester) async {
    const w = 320.0;
    await pump(tester, width: w, active: 'ALL');

    final trackRect = tester.getRect(find.byType(NmSegmentedFilter));
    for (final label in options.values) {
      final r = tester.getRect(find.text(label));
      expect(r.left >= trackRect.left - 1 && r.right <= trackRect.right + 1, isTrue,
          reason: '窄屏下 $label 仍须完整可见');
    }
  });

  testWidgets('点击某项回传正确的 key', (tester) async {
    String? tapped;
    await pump(
      tester,
      width: 390,
      active: 'ALL',
      onChanged: (k) => tapped = k,
    );

    await tester.tap(find.text('紧急'));
    await tester.pump();
    expect(tapped, 'URGENT');
  });

  testWidgets('仅激活项使用主题色实底', (tester) async {
    await pump(tester, width: 390, active: 'TASK');

    // 激活项文字为白色（实底上），非激活为次级色。
    final activeText = tester.widget<Text>(find.text('任务'));
    expect(activeText.style?.color, NmTokens.textInverse,
        reason: '激活项应为白字');

    final inactiveText = tester.widget<Text>(find.text('全部'));
    expect(inactiveText.style?.color, NmTokens.textSecondary,
        reason: '非激活项应为次级色文字');
  });

  testWidgets('激活项加粗以强化层级', (tester) async {
    await pump(tester, width: 390, active: 'ALL');

    final active = tester.widget<Text>(find.text('全部'));
    final inactive = tester.widget<Text>(find.text('任务'));
    expect(active.style?.fontWeight, FontWeight.w600);
    expect(inactive.style?.fontWeight, FontWeight.w500);
  });
}
