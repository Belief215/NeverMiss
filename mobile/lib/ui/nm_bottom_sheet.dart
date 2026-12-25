import 'package:flutter/material.dart';

import 'nm_gestures.dart';
import 'nm_theme.dart';
import 'nm_tokens.dart';

/// 底部抽屉统一外壳（M4-2a 窗口规范）。
///
/// 统一处理：**层级、顶圆角（24px）、统一遮罩、进出动画、顶部安全区、底部安全区、
/// 键盘即时避让（无补间抖动）、拖拽条与左边缘侧滑返回**。
///
/// ## 两个真机实测不可破坏的硬约束
/// 1. 必须 `useSafeArea: false` 并于打开前读取 `topInset`，保留 `viewInsets.bottom`
///    让键盘避让生效，同时用 `SizedBox(height: topInset)` 确保不覆盖状态栏；
/// 2. 高度取自 `LayoutBuilder` 父级约束，且高度容器**不得**用 `AnimatedContainer`
///    补间（键盘自身已有系统动画，叠加补间会导致慢半拍与收起抖动）。
class NmBottomSheet extends StatelessWidget {
  const NmBottomSheet({
    super.key,
    required this.child,
    required this.topInset,
    this.heightFactor = 0.88,
    this.topRadius = NmTokens.sheetTopRadius,
    this.showHandle = true,
    this.backgroundColor,
    this.enableEdgeSwipeBack = true,
  });

  final Widget child;

  /// 顶部安全区高度，必须在打开抽屉前从页面上下文读取。
  final double topInset;

  final double heightFactor;
  final double topRadius;
  final bool showHandle;
  final Color? backgroundColor;
  final bool enableEdgeSwipeBack;

  /// 统一抽屉进出动画风格（280ms 弹出 / 220ms 收起）。
  static const AnimationStyle defaultAnimationStyle = AnimationStyle(
    duration: Duration(milliseconds: 280),
    reverseDuration: Duration(milliseconds: 220),
    curve: NmTokens.easeStandard,
    reverseCurve: Curves.easeInCubic,
  );

  /// 固定比例抽屉统一入口（如 0.78 详情 / 0.88 选择器 / 1.0 全屏聊天）。
  static Future<T?> show<T>(
    BuildContext context, {
    required Widget child,
    double heightFactor = 0.88,
    bool showHandle = true,
    Color barrierColor = NmTokens.scrim,
    bool dismissible = true,
    Color? backgroundColor,
    bool enableEdgeSwipeBack = true,
  }) {
    final topInset = MediaQuery.of(context).padding.top;

    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: barrierColor,
      isDismissible: dismissible,
      enableDrag: dismissible,
      useSafeArea: false,
      sheetAnimationStyle: defaultAnimationStyle,
      constraints: const BoxConstraints(maxHeight: double.infinity),
      builder: (_) => NmBottomSheet(
        topInset: topInset,
        heightFactor: heightFactor,
        showHandle: showHandle,
        backgroundColor: backgroundColor,
        enableEdgeSwipeBack: dismissible && enableEdgeSwipeBack,
        child: child,
      ),
    );
  }

  /// 自适应内容高度的紧凑抽屉（用于工具菜单、文件来源详情等，替代裸 `showModalBottomSheet`）。
  static Future<T?> showCompact<T>(
    BuildContext context, {
    required Widget child,
    bool showHandle = true,
    Color barrierColor = NmTokens.scrim,
    bool dismissible = true,
    Color? backgroundColor,
  }) {
    final topInset = MediaQuery.of(context).padding.top;
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: barrierColor,
      isDismissible: dismissible,
      enableDrag: dismissible,
      useSafeArea: false,
      sheetAnimationStyle: defaultAnimationStyle,
      constraints: const BoxConstraints(maxHeight: double.infinity),
      builder: (ctx) {
        final c = ctx.nmColors;
        final keyboard = MediaQuery.of(ctx).viewInsets.bottom;
        final maxHeight =
            (MediaQuery.sizeOf(ctx).height - topInset - keyboard).clamp(
          180.0,
          double.infinity,
        );
        return Padding(
          padding: EdgeInsets.only(top: topInset, bottom: keyboard),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: backgroundColor ?? c.surfaceCard,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(NmTokens.sheetTopRadius),
                ),
                boxShadow: NmTokens.shadowFloating,
              ),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showHandle) const NmSheetDragHandle(),
                    Flexible(child: child),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 两段式吸附拖拽抽屉（如日程时间线半屏 0.65 ↔ 全屏 0.92）。
  static Future<T?> showDraggable<T>(
    BuildContext context, {
    required Widget Function(
      BuildContext context,
      ScrollController scrollController,
    ) builder,
    double initialChildSize = 0.65,
    double minChildSize = 0.65,
    double maxChildSize = 0.92,
    List<double>? snapSizes,
    bool showHandle = true,
    Color barrierColor = NmTokens.scrim,
    bool dismissible = true,
    Color? backgroundColor,
    bool enableEdgeSwipeBack = true,
  }) {
    final topInset = MediaQuery.of(context).padding.top;
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: barrierColor,
      isDismissible: dismissible,
      enableDrag: dismissible,
      useSafeArea: false,
      sheetAnimationStyle: defaultAnimationStyle,
      constraints: const BoxConstraints(maxHeight: double.infinity),
      builder: (ctx) {
        final c = ctx.nmColors;
        return Padding(
          padding: EdgeInsets.only(top: topInset),
          child: NmEdgeSwipeBack(
            enabled: dismissible && enableEdgeSwipeBack,
            child: DraggableScrollableSheet(
              initialChildSize: initialChildSize,
              minChildSize: minChildSize,
              maxChildSize: maxChildSize,
              snap: true,
              snapSizes: snapSizes ?? [minChildSize, maxChildSize],
              builder: (sheetCtx, scrollController) => Container(
                decoration: BoxDecoration(
                  color: backgroundColor ?? c.surfaceCard,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(NmTokens.sheetTopRadius),
                  ),
                  boxShadow: NmTokens.shadowFloating,
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    if (showHandle) const NmSheetDragHandle(),
                    Expanded(child: builder(sheetCtx, scrollController)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.of(context).viewInsets.bottom;

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxHeight - topInset;
        var target = available * heightFactor;
        if (heightFactor >= 1.0) target = available;
        final ceiling = (available - keyboard).clamp(180.0, available);
        final height = target.clamp(180.0, ceiling).toDouble();

        return Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SizedBox(height: topInset),
            Padding(
              padding: EdgeInsets.only(bottom: keyboard),
              child: _panel(context, height),
            ),
          ],
        );
      },
    );
  }

  /// 抽屉可见面板（注意：保持为 `NmBottomSheet` 下第一个 `Container`，满足单测几何断言）。
  Widget _panel(BuildContext context, double height) {
    final c = context.nmColors;
    final content = Column(
      children: [
        if (showHandle) const NmSheetDragHandle(),
        Expanded(child: child),
      ],
    );

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: backgroundColor ?? c.surfaceCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(topRadius)),
        boxShadow: NmTokens.shadowFloating,
      ),
      clipBehavior: Clip.antiAlias,
      child: enableEdgeSwipeBack
          ? NmEdgeSwipeBack(child: content)
          : content,
    );
  }
}

/// 统一的底部抽屉顶部拖拽条（36×4 居中胶囊）。
class NmSheetDragHandle extends StatelessWidget {
  const NmSheetDragHandle({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return SizedBox(
      height: 22,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          width: 36,
          height: 4,
          margin: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(
            color: c.borderStrong,
            borderRadius: BorderRadius.circular(NmTokens.radiusPill),
          ),
        ),
      ),
    );
  }
}

/// 统一的抽屉头部栏：左侧标题与副标题，右侧自定义操作或 44×44 关闭按钮。
class NmSheetHeader extends StatelessWidget {
  const NmSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.showClose = true,
    this.showDivider = true,
    this.padding = const EdgeInsets.fromLTRB(20, 4, 12, 12),
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool showClose;
  final bool showDivider;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return Container(
      decoration: showDivider
          ? BoxDecoration(
              color: c.surfaceCard,
              border: Border(bottom: BorderSide(color: c.divider)),
            )
          : null,
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: NmTextStyles.sectionTitle.copyWith(
                    fontSize: 17,
                    color: c.inkPrimary,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NmTextStyles.caption.copyWith(color: c.inkMuted),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: NmSpace.xs),
            trailing!,
          ],
          if (showClose)
            IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              tooltip: '关闭',
              constraints: const BoxConstraints(
                minWidth: NmTokens.touchTarget,
                minHeight: NmTokens.touchTarget,
              ),
              icon: Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.surfaceSubtle,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.close_rounded, size: 16, color: c.inkMuted),
              ),
            ),
        ],
      ),
    );
  }
}
