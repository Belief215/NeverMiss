import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/ui/nm_state.dart';

/// 空态/错误态必须**真正居中**。
///
/// 真实发生过的问题：`NmStateView` 的 Column 用默认 crossAxisAlignment，
/// 当父级给出紧约束时列会收缩到内容宽度并靠左，看起来"没居中"——
/// 而此前的断言只检查"文字存在"，完全抓不到。
///
/// 这里用几何断言：元素中心必须落在可用宽度的中点附近。
void main() {
  const width = 400.0;

  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.binding.setSurfaceSize(const Size(width, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        // 刻意放进一个紧约束的 Column —— 复现"列收缩到内容宽度"的场景。
        home: Scaffold(
          body: Column(children: [child]),
        ),
      ),
    );
    await tester.pump();
  }

  /// 断言某元素的水平中心接近屏幕中点。
  void expectCentered(WidgetTester tester, Finder finder, {String? reason}) {
    final rect = tester.getRect(finder);
    final center = rect.center.dx;
    expect(
      (center - width / 2).abs() <= 2,
      isTrue,
      reason: reason ?? '应水平居中：center=${center.toStringAsFixed(1)}, 期望=${width / 2}',
    );
  }

  testWidgets('空态在紧约束下仍居中（图标/标题/描述）', (tester) async {
    await pump(
      tester,
      const NmStateView.empty(
        icon: Icons.check_circle_outline,
        title: '今日暂无待处理任务',
        description: '群聊中出现任务、日程或文件时会自动汇总到这里。',
      ),
    );

    expectCentered(tester, find.byIcon(Icons.check_circle_outline), reason: '图标应居中');
    // 同时断言**描述行**居中：描述文字较长且换行，若容器收缩靠左，
    // 它的中心会明显偏左——这比只断言短标题更能暴露问题。
    expectCentered(
      tester,
      find.text('群聊中出现任务、日程或文件时会自动汇总到这里。'),
      reason: '描述文字应居中',
    );
  });

  testWidgets('错误态的图标与重试按钮居中', (tester) async {
    await pump(
      tester,
      NmStateView.error(title: '今日关键任务暂时无法加载。', onRetry: () {}),
    );

    expectCentered(tester, find.byIcon(Icons.error_outline), reason: '错误图标应居中');
    expectCentered(tester, find.text('今日关键任务暂时无法加载。'), reason: '错误标题应居中');
    // 断言**按钮整体**居中，而不是按钮内的文字：TextButton.icon 是
    // 「图标 + 文字」的组合，组合整体居中时文字天然会偏右一点。
    // 断言文字居中会误判成失败——这是断言对象选错，不是布局问题。
    final retry = find.byType(TextButton);
    expect(retry, findsOneWidget);
    expectCentered(tester, retry, reason: '重试按钮整体应居中');
  });

  testWidgets('空态占满可用宽度（不收缩到内容宽度）', (tester) async {
    await pump(
      tester,
      const NmStateView.empty(
        icon: Icons.folder_open_outlined,
        title: '今日暂无同步完成的文件',
        description: '群聊中的附件同步完成后会出现在这里。',
      ),
    );

    // stretch 之后，标题容器的宽度应接近可用宽度，而不是文字本身的宽度。
    final titleRect = tester.getRect(find.text('今日暂无同步完成的文件'));
    expect(
      titleRect.width > width * 0.8,
      isTrue,
      reason: '标题应撑满可用宽度（stretch），实际宽度=${titleRect.width}',
    );
  });

  testWidgets('加载态居中', (tester) async {
    await pump(tester, const NmStateView.loading(title: '正在加载…'));
    final rect = tester.getRect(find.byType(CircularProgressIndicator));
    expect(
      (rect.center.dx - width / 2).abs() <= 2,
      isTrue,
      reason: '加载指示器应居中，实际 center=${rect.center.dx}',
    );
  });
}
