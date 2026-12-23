import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/ui/nm_context_menu.dart';

/// 长按上下文菜单。按维护者要求：
/// - 弹出位置**取决于手指触点**；
/// - **自适应屏幕**——靠近右/下边缘时翻转，保证完整可见。
///
/// 菜单由脚本调用弹窗，因此断言"菜单可见"不够——必须断言**位置**：
/// 一个跑到屏幕外的菜单在 widget 树里同样"存在"。
void main() {
  const screen = Size(400, 800);

  /// 在 [touch] 处弹出菜单，返回菜单卡片的位置。
  ///
  /// **位置在测试主体里读取**，不在弹窗回调里——回调是异步的，
  /// 在 `pumpAndSettle` 之后才可能执行完，提前读取会拿到未初始化的值。
  Future<Rect> showAt(WidgetTester tester, Offset touch) async {
    await tester.binding.setSurfaceSize(screen);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => NmContextMenu.show(
                  context,
                  globalPosition: touch,
                  items: [
                    NmMenuItem(
                      label: '重命名',
                      icon: Icons.edit_outlined,
                      onSelected: () {},
                    ),
                    NmMenuItem(
                      label: '删除',
                      icon: Icons.delete_outline,
                      destructive: true,
                      onSelected: () {},
                    ),
                  ],
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    // 整张菜单卡片的位置（含内边距），比单个文字更准确。
    return tester.getRect(find.byType(Material).last);
  }

  testWidgets('菜单出现在手指触点附近', (tester) async {
    final rect = await showAt(tester, const Offset(80, 200));
    // 触点 x=80 不与菜单左边界相差太远（允许夹边距的少量修正）。
    expect((rect.left - 80).abs() < 40, isTrue,
        reason: '菜单左边界应贴近触点 x=80，实际 ${rect.left}');
    expect(rect.top >= 200 - 1, isTrue,
        reason: '触点在上半屏时菜单应向下展开，实际 top=${rect.top}');
  });

  testWidgets('触点靠近右边缘时菜单向左收，不溢出屏幕', (tester) async {
    final rect = await showAt(tester, const Offset(395, 200));
    expect(rect.right <= screen.width, isTrue,
        reason: '菜单右边界 ${rect.right} 不得超出屏幕宽度 ${screen.width}');
  });

  testWidgets('触点靠近下边缘时菜单向上翻转，不溢出屏幕', (tester) async {
    final rect = await showAt(tester, const Offset(80, 795));
    expect(rect.bottom <= screen.height, isTrue,
        reason: '菜单底边界 ${rect.bottom} 不得超出屏幕高度 ${screen.height}');
    expect(rect.top >= 0, isTrue, reason: '翻转后不得跑到屏幕上方之外');
  });

  testWidgets('触点贴近右下角时依然完整可见', (tester) async {
    final rect = await showAt(tester, const Offset(398, 798));
    expect(rect.right <= screen.width, isTrue);
    expect(rect.bottom <= screen.height, isTrue);
    expect(rect.left >= 0, isTrue);
    expect(rect.top >= 0, isTrue);
  });

  testWidgets('危险项（删除）用红色，普通项不用', (tester) async {
    await showAt(tester, const Offset(80, 200));
    final deleteText = tester.widget<Text>(find.text('删除'));
    expect(deleteText.style?.color, const Color(0xFFDC2626),
        reason: '删除是破坏性操作，需用红色提示');
    final renameText = tester.widget<Text>(find.text('重命名'));
    expect(renameText.style?.color, isNot(const Color(0xFFDC2626)));
  });
}
