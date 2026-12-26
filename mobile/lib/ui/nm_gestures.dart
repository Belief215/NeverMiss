/// 统一滑动手势基础设施（滚动惯性/回弹、下拉刷新、左边缘侧滑返回）。
///
/// 对应 `mobile/DESIGN_SYSTEM.md` §9 手势体验规范：
/// 1. 滚动惯性/回弹：统一采用带快速减速的 `BouncingScrollPhysics`，内容不足一屏也可触发刷新与顺滑回弹；
/// 2. 下拉刷新：`NmRefreshIndicator` 统一品牌钴蓝指示器与轻触觉反馈；
/// 3. 侧滑返回：`NmEdgeSwipeBack` 严格限定左边缘 `28px` 起始向右拖，避免与内容区横向滚动/左滑快捷操作冲突。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'nm_theme.dart';
import 'nm_tokens.dart';

/// 统一滚动物理效果。
abstract final class NmScrollPhysics {
  /// 列表与横向画廊用：自然惯性 + 边缘弹性回弹。
  static const ScrollPhysics bouncing = BouncingScrollPhysics(
    decelerationRate: ScrollDecelerationRate.fast,
  );

  /// 支持下拉刷新的页面主滚动用：即便内容不足一屏也可弹性下拉触发刷新。
  static const ScrollPhysics bouncingAlwaysScrollable =
      AlwaysScrollableScrollPhysics(parent: bouncing);

  /// 底部抽屉内部列表滚动物理：滚动到顶时不再吃掉向下过滚，
  /// 使外层 `BottomSheet` / `DraggableScrollableSheet` 能无缝接力下拉关闭。
  static const ScrollPhysics sheet = ClampingScrollPhysics();
}

/// 统一下拉刷新容器。
class NmRefreshIndicator extends StatelessWidget {
  const NmRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.displacement = 32,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final double displacement;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return RefreshIndicator(
      color: c.brand,
      backgroundColor: c.surfaceCard,
      displacement: displacement,
      strokeWidth: 2.2,
      onRefresh: () async {
        HapticFeedback.selectionClick();
        await onRefresh();
      },
      child: child,
    );
  }
}

/// 二级全屏/详情抽屉的双侧边缘侧滑返回容器（左边缘右滑 + 右边缘左滑）。
///
/// **手势冲突防线**：
/// - 仅在手指落点位于左边缘 `<= edgeWidth` 向右拖、或右边缘 `<= edgeWidth` 向左拖时响应；
/// - 中部区域完全透传，绝不抢占内容区横向画廊或卡片交互；
/// - 拖动超过阈值（28% 屏宽或甩动速度 > 360px/s）即触发 [onDismiss]（默认 `Navigator.maybePop`），
///   否则平滑回弹归位。
class NmEdgeSwipeBack extends StatefulWidget {
  const NmEdgeSwipeBack({
    super.key,
    required this.child,
    this.enabled = true,
    this.enableRightEdge = true,
    this.edgeWidth = 28,
    this.dismissFraction = 0.28,
    this.dismissVelocity = 360,
    this.onDismiss,
  });

  final Widget child;
  final bool enabled;
  final bool enableRightEdge;
  final double edgeWidth;
  final double dismissFraction;
  final double dismissVelocity;
  final VoidCallback? onDismiss;

  @override
  State<NmEdgeSwipeBack> createState() => _NmEdgeSwipeBackState();
}

class _NmEdgeSwipeBackState extends State<NmEdgeSwipeBack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _snapController = AnimationController(
    vsync: this,
    duration: NmTokens.motionFast,
  );
  late final CurvedAnimation _snapCurve = CurvedAnimation(
    parent: _snapController,
    curve: NmTokens.easeStandard,
  );

  double _snapStartOffset = 0;
  double _dragOffset = 0;
  bool _tracking = false;
  int _activeSign = 1; // +1 = 左边缘右滑, -1 = 右边缘左滑

  @override
  void initState() {
    super.initState();
    _snapController.addListener(_handleSnapTick);
  }

  void _handleSnapTick() {
    if (!mounted) return;
    setState(() {
      _dragOffset = _snapStartOffset * (1.0 - _snapCurve.value);
    });
  }

  @override
  void dispose() {
    _snapController.removeListener(_handleSnapTick);
    _snapCurve.dispose();
    _snapController.dispose();
    super.dispose();
  }

  void _onDragStart(int sign, DragStartDetails details) {
    if (!widget.enabled) return;
    _snapController.stop();
    setState(() {
      _tracking = true;
      _activeSign = sign;
      _dragOffset = 0;
    });
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_tracking) return;
    final width = context.size?.width ?? 360;
    final next = _dragOffset + details.delta.dx;
    setState(() {
      _dragOffset = _activeSign > 0
          ? next.clamp(0.0, width)
          : next.clamp(-width, 0.0);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_tracking) return;
    _tracking = false;
    final width = context.size?.width ?? 360;
    final signedDistance = _dragOffset * _activeSign;
    final signedVelocity = details.velocity.pixelsPerSecond.dx * _activeSign;
    final shouldDismiss =
        signedDistance >= width * widget.dismissFraction ||
        signedVelocity >= widget.dismissVelocity;

    if (shouldDismiss) {
      HapticFeedback.lightImpact();
      final dismiss = widget.onDismiss;
      if (dismiss != null) {
        dismiss();
      } else {
        Navigator.of(context).maybePop();
      }
      setState(() => _dragOffset = 0);
      return;
    }

    _snapStartOffset = _dragOffset;
    _snapController
      ..reset()
      ..forward();
  }

  void _onDragCancel() {
    if (!_tracking) return;
    _tracking = false;
    setState(() => _dragOffset = 0);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    final width = MediaQuery.sizeOf(context).width;
    final progress =
        width > 0 ? (_dragOffset.abs() / width).clamp(0.0, 1.0) : 0.0;

    return Stack(
      children: [
        Transform.translate(
          offset: Offset(_dragOffset, 0),
          child: Opacity(
            opacity: (1 - progress * 0.18).clamp(0.82, 1.0),
            child: widget.child,
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: widget.edgeWidth,
          child: GestureDetector(
            key: const ValueKey('nm-edge-swipe-zone'),
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (d) => _onDragStart(1, d),
            onHorizontalDragUpdate: _onDragUpdate,
            onHorizontalDragEnd: _onDragEnd,
            onHorizontalDragCancel: _onDragCancel,
          ),
        ),
        if (widget.enableRightEdge)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: widget.edgeWidth,
            child: GestureDetector(
              key: const ValueKey('nm-right-edge-swipe-zone'),
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (d) => _onDragStart(-1, d),
              onHorizontalDragUpdate: _onDragUpdate,
              onHorizontalDragEnd: _onDragEnd,
              onHorizontalDragCancel: _onDragCancel,
            ),
          ),
      ],
    );
  }
}
