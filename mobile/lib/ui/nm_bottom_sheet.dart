import 'package:flutter/material.dart';

import 'nm_tokens.dart';

/// 底部抽屉外壳。统一处理**高度、顶部安全区、键盘避让、圆角、拖拽条**。
///
/// **职责边界**：本组件只提供"壳"——底色、圆角、阴影、拖拽条、键盘避让。
/// 页面内容**不得**再画一份拖拽条或圆角，否则会出现"套了两层"的观感。
///
/// ## 两个真机实测得出的结论
///
/// **一、不能用 `useSafeArea: true`**
///
/// `showModalBottomSheet` 的两个取值各缺一半：
/// - `true`：modal 在外层包 `SafeArea`，顶部位置对了，**但它同时消费掉
///   `viewInsets`**——抽屉内读到的 `viewInsets.bottom` 恒为 0
///   （实测：键盘已弹出而 `kb=0`），键盘避让完全失效。
/// - `false`：`viewInsets` 可读，但 modal 会 `removePadding(removeTop: true)`
///   把顶部安全区清零。
///
/// 因此取 `false`（保住键盘高度），并在 [show] 里**于打开抽屉之前**从页面
/// 上下文取好 `topInset` 传进来——那一刻它还没被清零。
///
/// **二、不能用 `MediaQuery.size.height` 算高度**
///
/// 在 modal 内部它与真实视口不一致（实测父级约束 800 而
/// `MediaQuery.size.height` 报 600），会让抽屉缩成一半。
/// 因此高度取自 [LayoutBuilder] 的父级约束。
///
/// 键盘避让**不做补间**：键盘自身已有系统动画，再插值会叠加成"慢半拍"，
/// 收起时还会因反向补间而抖动。
class NmBottomSheet extends StatelessWidget {
  /// 内容占可用高度的比例（0–1）。对应 H5 的 `100dvh` / `88dvh`。
  const NmBottomSheet({
    super.key,
    required this.child,
    required this.topInset,
    this.heightFactor = 0.88,
    this.topRadius = 28,
    this.showHandle = true,
  });

  final Widget child;

  /// 顶部安全区高度。必须在**打开抽屉之前**取好（modal 内部读不到）。
  final double topInset;

  final double heightFactor;
  final double topRadius;

  /// 是否显示顶部拖拽条。内容**不应**自己再画一条。
  final bool showHandle;

  /// 弹出抽屉的统一入口。返回抽屉的关闭结果。
  static Future<T?> show<T>(
    BuildContext context, {
    required Widget child,
    double heightFactor = 0.88,
    bool showHandle = true,
    Color barrierColor = const Color(0x80111827),
    bool dismissible = true,
  }) {
    // **在这里取顶部安全区**：此时仍是页面上下文，`padding.top` 有效。
    // 一旦进入 modal builder，它就被 `removePadding(removeTop: true)` 清零。
    final topInset = MediaQuery.of(context).padding.top;

    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: barrierColor,
      isDismissible: dismissible,
      enableDrag: dismissible,
      useSafeArea: false,
      // 禁用 modal 的默认高度上限：Flutter 内部公式是
      // `maxHeight: constraints.maxHeight * 9/16`，会让 100dvh / 88dvh 失效。
      constraints: const BoxConstraints(maxHeight: double.infinity),
      builder: (_) => NmBottomSheet(
        topInset: topInset,
        heightFactor: heightFactor,
        showHandle: showHandle,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 键盘高度。这里能正常读到——因为外层用的是 useSafeArea: false。
    final keyboard = MediaQuery.of(context).viewInsets.bottom;

    // 高度必须取自父级约束，不能用 MediaQuery.size.height（见类注释）。
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxHeight - topInset;
        var target = available * heightFactor;
        if (heightFactor >= 1.0) target = available;
        // 键盘弹起时让出键盘高度；下限保护避免极端情况下塌成 0。
        final ceiling = (available - keyboard).clamp(180.0, available);
        final height = target.clamp(180.0, ceiling).toDouble();

        return Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            // 顶部让出安全区：抽屉从状态栏下沿开始，不覆盖状态栏。
            // 用 SizedBox 显式占位——外层 Align 会忽略纯 Padding。
            SizedBox(height: topInset),
            // 键盘避让：整体上移键盘高度，输入框因此被顶起。
            // 刻意不做补间——键盘自身已在动，再插值会慢半拍、收起时抖动。
            Padding(
              padding: EdgeInsets.only(bottom: keyboard),
              child: _panel(context, height),
            ),
          ],
        );
      },
    );
  }

  /// 抽屉的可见面板：底色、圆角、阴影、拖拽条。
  Widget _panel(BuildContext context, double height) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: NmTokens.bgCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(topRadius)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            offset: Offset(0, -10),
            blurRadius: 40,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (showHandle) _handle(),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _handle() {
    return SizedBox(
      height: 24,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          width: 36,
          height: 4,
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: NmTokens.borderLight,
            borderRadius: BorderRadius.circular(NmTokens.radiusPill),
          ),
        ),
      ),
    );
  }
}
