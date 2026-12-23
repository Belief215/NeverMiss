import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/ui/nm_bottom_sheet.dart';

/// 回归：底部抽屉必须**避让虚拟键盘**。
///
/// 真实缺陷（维护者指出）：助理页的输入框被虚拟键盘遮挡。
/// 根因是 `showModalBottomSheet` **自己不处理 viewInsets**——已用测试实测确认：
/// 键盘弹起时抽屉内容的 y 坐标完全不变，即被键盘盖住。
///
/// 因此 [NmBottomSheet] 必须显式把键盘高度转成底部内边距。本测试锁死这一点，
/// 并把「不加该处理的后果」一并断言下来，避免将来被误删。
void main() {
  const screen = Size(400, 800);
  // 注意：FakeViewPadding 的单位是**物理像素**，需乘 DPR 才是逻辑像素。
  // 测试环境 DPR=3，因此 300 物理像素 = 100 逻辑像素。
  const keyboardPhysical = 300.0;

  testWidgets('键盘弹起时抽屉整体上移，输入框不被遮挡', (tester) async {
    await tester.binding.setSurfaceSize(screen);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.view.viewInsets = FakeViewPadding.zero;
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => NmBottomSheet.show<void>(
                context,
                heightFactor: 1.0,
                child: const Align(
                  alignment: Alignment.bottomCenter,
                  child: Text('输入框', key: ValueKey('composer')),
                ),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    final before = tester.getRect(find.byKey(const ValueKey('composer')));

    // 在抽屉已打开的状态下弹出键盘（同一个抽屉实例，不重新 pumpWidget）。
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboardPhysical);
    await tester.pumpAndSettle();

    final after = tester.getRect(find.byKey(const ValueKey('composer')));
    final dpr = tester.view.devicePixelRatio;
    // 视口高度取**逻辑高度**。注意 physicalSize 在 setSurfaceSize 之后
    // 未必与传入值一致（实测 400x800 -> physical 800x600），因此必须从
    // 同一来源推导，不能写死 screen.height。
    final viewport = tester.getRect(find.byType(MaterialApp)).height;
    // 键盘的逻辑高度。
    final keyboardLogical = keyboardPhysical / dpr;

    expect(
      after.bottom <= viewport - keyboardLogical + 1,
      isTrue,
      reason: '输入框底边 ${after.bottom} 必须 <= ${viewport - keyboardLogical}'
          '（键盘上沿），否则会被遮挡',
    );
    expect(after.bottom, lessThan(before.bottom),
        reason: '键盘弹起后输入框应上移，实际未移动');
  });

  testWidgets('反例记录：不加键盘处理时输入框会被遮挡', (tester) async {
    // 直接用 showModalBottomSheet（无 NmBottomSheet 的处理）。
    await tester.binding.setSurfaceSize(screen);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboardPhysical);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => const SizedBox(
                  height: 800,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Text('裸输入框', key: ValueKey('bare')),
                  ),
                ),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    final rect = tester.getRect(find.byKey(const ValueKey('bare')));
    final viewport = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final keyboardLogical = keyboardPhysical / tester.view.devicePixelRatio;
    expect(
      rect.bottom > viewport - keyboardLogical,
      isTrue,
      reason: 'showModalBottomSheet 自身不避让键盘——这正是当年输入框被遮挡的根因，'
          '因此 NmBottomSheet 的 keyboard padding 不可删除',
    );
  });

  testWidgets('抽屉顶部停在状态栏下沿，不覆盖状态栏', (tester) async {
    await tester.binding.setSurfaceSize(screen);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // 顶部安全区（状态栏高度）。
    tester.view.padding = const FakeViewPadding(top: 90);
    addTearDown(tester.view.resetViewPadding);
    tester.view.viewInsets = FakeViewPadding.zero;
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => NmBottomSheet.show<void>(
                context,
                heightFactor: 1.0,
                child: const SizedBox.shrink(),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    // 测量**可见面板**（白色圆角容器）而不是 NmBottomSheet 外壳——
    // 外壳包含顶部安全区占位，其 top 天然是 0。
    final panel = tester.getRect(
      find
          .descendant(
            of: find.byType(NmBottomSheet),
            matching: find.byType(Container),
          )
          .first,
    );
    final dpr = tester.view.devicePixelRatio;
    final statusBar = 90 / dpr;

    expect(
      panel.top >= statusBar - 1,
      isTrue,
      reason: '抽屉可见面板顶部 ${panel.top} 必须在状态栏下沿 $statusBar 之下，'
          '否则会盖住状态栏、用户也没有可点击的遮罩区域来关闭',
    );
    // 同时断言它**确实填满了**状态栏以下的空间（不是缩成一半）。
    // 视口高度从**被测量的同一棵树**里取（MaterialApp 的实际尺寸），
    // 不用 tester.view.physicalSize —— setSurfaceSize 之后它与 MediaQuery
    // 未必同步（实测传入 400x800 时 MediaQuery 为 800x600），会导致假失败。
    final viewport = tester.getRect(find.byType(MaterialApp)).height;
    expect(
      (viewport - panel.bottom).abs() <= 2,
      isTrue,
      reason: '抽屉底边应贴到屏幕底部，实际 ${panel.bottom} vs $viewport',
    );
    expect(
      panel.height > viewport * 0.7,
      isTrue,
      reason: '聊天抽屉应占据状态栏以下的大部分空间，实际高度 ${panel.height}',
    );
  });

  testWidgets('键盘避让不做高度补间（避免慢半拍与收起抖动）', (tester) async {
    // 抽屉高度容器不得是 AnimatedContainer/AnimatedSize —— 键盘自身已有动画，
    // 再插值会叠加成延迟，收起时因反向补间而抖动。
    await tester.binding.setSurfaceSize(screen);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.view.viewInsets = FakeViewPadding.zero;
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => NmBottomSheet.show<void>(
                context,
                heightFactor: 1.0,
                child: const SizedBox.shrink(),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(NmBottomSheet),
        matching: find.byType(AnimatedContainer),
      ),
      findsNothing,
      reason: '外壳不得对高度做补间动画',
    );
  });

  testWidgets('聊天抽屉占满可用高度（100dvh 语义）', (tester) async {
    await tester.binding.setSurfaceSize(screen);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.view.viewInsets = FakeViewPadding.zero;
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => NmBottomSheet.show<void>(
                context,
                heightFactor: 1.0,
                child: const SizedBox.shrink(),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    final viewport = tester.getRect(find.byType(MaterialApp)).height;
    // 本测试设置了 90 物理像素的状态栏，换算成逻辑像素。
    final statusBar = 90 / tester.view.devicePixelRatio;
    final panel = tester.getRect(
      find
          .descendant(
            of: find.byType(NmBottomSheet),
            matching: find.byType(Container),
          )
          .first,
    );

    // heightFactor=1.0 时应**填满状态栏以下的全部空间**——不覆盖状态栏，
    // 也不留空隙。这正是维护者要的「填满 App 窗口」。
    expect(
      (panel.height - (viewport - statusBar)).abs() <= 2,
      isTrue,
      reason: '抽屉应填满状态栏以下的可用高度 ${viewport - statusBar}，'
          '实际 ${panel.height}',
    );
  });
}
