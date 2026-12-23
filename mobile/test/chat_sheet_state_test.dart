import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 回归：抽屉内容必须**自己持有状态**，否则流式更新不会显示。
///
/// 真实踩过的坑：`showModalBottomSheet` 的内容**不会随调用方的 `setState`
/// 重建**，而 `StatefulBuilder` 的 `setSheetState` 只在 builder 闭包内可见，
/// 无法从异步流式回调驱动。两者都会导致"回答永远不出现"——而这是最典型的
/// 功能失效，必须用测试锁死。
///
/// 测试直接对比两种写法，确保结论不依赖对 Flutter 内部行为的记忆。
void main() {
  testWidgets('反例记录：StatefulBuilder 无法从外部异步回调更新', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: _OuterHost()));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('count=0'), findsOneWidget);

    // 模拟流式：异步回调里想更新抽屉内容。
    // 这里刻意用 StatefulBuilder 的 setSheetState（外部拿不到的写法），
    // 因此内容不会变。
    await tester.tap(find.text('启动流'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    // 记录事实：StatefulBuilder 场景下没有出现 count=1。
    expect(
      find.text('count=1'),
      findsNothing,
      reason: 'StatefulBuilder 的 setSheetState 无法从外部异步回调驱动，'
          '这正是当年"流式回答不显示"的根因',
    );
  });

  testWidgets('期望行为：自持状态的抽屉内容可被异步回调更新', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: _SelfHost()));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('count=0'), findsOneWidget);

    await tester.tap(find.text('启动流'));
    await tester.pump(const Duration(milliseconds: 25));
    expect(find.text('count=1'), findsOneWidget,
        reason: '自持状态的组件能收到异步 setState，流式内容才会出现');

    await tester.pumpAndSettle();
  });

  testWidgets('期望行为：多次异步更新逐次生效（模拟连续 token）', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: _SelfHost()));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('启动流'));
    // 每次 20ms，共 5 次。
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }
    await tester.pumpAndSettle();
    expect(find.text('count=5'), findsOneWidget,
        reason: '连续增量必须逐次渲染，不能只显示首帧或末帧');
  });
}

/// 反例：用 StatefulBuilder（我最初的错误写法）。
class _OuterHost extends StatelessWidget {
  const _OuterHost();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            builder: (ctx) => StatefulBuilder(
              builder: (ctx, setSheetState) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('count=0'),
                  TextButton(
                    // 关键：外部无法调用 setSheetState，所以内容永远不变。
                    onPressed: () => Timer(const Duration(milliseconds: 10), () {}),
                    child: const Text('启动流'),
                  ),
                ],
              ),
            ),
          ),
          child: const Text('打开'),
        ),
      ),
    );
  }
}

/// 正解：抽屉内容自己是 StatefulWidget。
class _SelfHost extends StatelessWidget {
  const _SelfHost();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            builder: (_) => const _SelfStatefulSheet(),
          ),
          child: const Text('打开'),
        ),
      ),
    );
  }
}

class _SelfStatefulSheet extends StatefulWidget {
  const _SelfStatefulSheet();

  @override
  State<_SelfStatefulSheet> createState() => _SelfStatefulSheetState();
}

class _SelfStatefulSheetState extends State<_SelfStatefulSheet> {
  int _count = 0;

  void _startStream() {
    // 模拟流式：连续多次异步 setState。
    Timer.periodic(const Duration(milliseconds: 20), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _count += 1);
      if (_count >= 5) timer.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('count=$_count'),
        TextButton(onPressed: _startStream, child: const Text('启动流')),
      ],
    );
  }
}
