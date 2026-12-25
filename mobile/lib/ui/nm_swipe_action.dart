import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'nm_tokens.dart';

/// 列表左滑快捷操作协调器：同一列表内滑开新条目时自动收起先前已展开的条目。
typedef NmSwipeGroupController = ValueNotifier<Object?>;

/// 左滑快捷操作手势容器。
///
/// 升级 M4-2a 手势规范：
/// - 仅响应左向水平拖动，向右拖不出容器，垂直滚动仍由父级 `Scrollable` 顺畅接管；
/// - 支持快速左甩（`vx < -280`）直接吸附展开、快速右甩（`vx > 280`）直接回弹关闭；
/// - 支持 [groupController] + [itemKey] 同组互斥收起；
/// - 展开状态下轻点卡片优先平滑收起，避免误触穿透；
/// - 展开与触发操作时提供轻触觉反馈。
class NmSwipeAction extends StatefulWidget {
  const NmSwipeAction({
    super.key,
    required this.child,
    required this.actionLabel,
    this.actionColor = NmTokens.green500,
    this.actionIcon,
    this.onAction,
    this.threshold = -80,
    this.withResistance = false,
    this.strictEquality = true,
    this.radius = NmTokens.radiusMd,
    this.groupController,
    this.itemKey,
  });

  final Widget child;

  /// 操作区文案，例如「标记已处理」。
  final String actionLabel;
  final Color actionColor;
  final IconData? actionIcon;

  /// 点击操作区时触发。
  final VoidCallback? onAction;

  /// 触发打开/关闭的位移阈值（负值）。
  final double threshold;

  /// 超出阈值后是否带阻尼。
  final bool withResistance;

  /// "已打开"的判定是否用严格相等。
  final bool strictEquality;

  final double radius;

  /// 可选同组互斥控制器：其他条目展开时自动收起本条目。
  final NmSwipeGroupController? groupController;

  /// 本条目在 [groupController] 中的唯一标识。
  final Object? itemKey;

  @override
  State<NmSwipeAction> createState() => _NmSwipeActionState();
}

class _NmSwipeActionState extends State<NmSwipeAction> {
  double _offset = 0;
  double _startOffset = 0;
  double _startX = 0;
  bool _dragging = false;

  static const double _actionWidth = 84;
  static const double _flingVelocity = 280;

  bool get _isOpen => widget.strictEquality
      ? _offset == widget.threshold
      : _offset <= widget.threshold;

  @override
  void initState() {
    super.initState();
    widget.groupController?.addListener(_onGroupChanged);
  }

  @override
  void didUpdateWidget(covariant NmSwipeAction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.groupController != widget.groupController) {
      oldWidget.groupController?.removeListener(_onGroupChanged);
      widget.groupController?.addListener(_onGroupChanged);
    }
  }

  @override
  void dispose() {
    widget.groupController?.removeListener(_onGroupChanged);
    super.dispose();
  }

  void _onGroupChanged() {
    final active = widget.groupController?.value;
    if (active != widget.itemKey && _offset != 0 && mounted) {
      setState(() => _offset = 0);
    }
  }

  void _close() {
    if (_offset != 0) {
      setState(() => _offset = 0);
    }
    if (widget.groupController?.value == widget.itemKey) {
      widget.groupController?.value = null;
    }
  }

  void _onDragStart(DragStartDetails d) {
    _startX = d.globalPosition.dx;
    _startOffset = _offset;
    setState(() => _dragging = true);
  }

  void _onDragUpdate(DragUpdateDetails d) {
    final deltaX = d.globalPosition.dx - _startX;
    setState(() {
      if (_startOffset < 0) {
        final next = _startOffset + deltaX;
        if (next >= 0) {
          _offset = 0;
          return;
        }
        if (next < widget.threshold) {
          _offset = widget.withResistance
              ? widget.threshold + (next - widget.threshold) * 0.2
              : widget.threshold;
          return;
        }
        _offset = next;
        return;
      }

      if (deltaX > 0) {
        _offset = 0;
        return;
      }
      if (deltaX < widget.threshold) {
        _offset = widget.withResistance
            ? widget.threshold + (deltaX - widget.threshold) * 0.2
            : widget.threshold;
        return;
      }
      _offset = deltaX;
    });
  }

  void _onDragEnd(DragEndDetails d) {
    final vx = d.velocity.pixelsPerSecond.dx;
    final bool open;
    if (vx <= -_flingVelocity) {
      open = true;
    } else if (vx >= _flingVelocity) {
      open = false;
    } else {
      open = _offset < widget.threshold / 2;
    }

    final wasOpen = _isOpen;
    setState(() {
      _dragging = false;
      _offset = open ? widget.threshold : 0;
    });

    if (open) {
      if (!wasOpen) HapticFeedback.lightImpact();
      if (widget.groupController != null && widget.itemKey != null) {
        widget.groupController!.value = widget.itemKey;
      }
    } else if (widget.groupController?.value == widget.itemKey) {
      widget.groupController?.value = null;
    }
  }

  void _onDragCancel() {
    setState(() {
      _dragging = false;
      _offset = _offset < widget.threshold / 2 ? widget.threshold : 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: Stack(
        children: [
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: _actionWidth,
            child: Material(
              color: widget.actionColor,
              borderRadius: BorderRadius.circular(widget.radius),
              child: InkWell(
                onTap: widget.onAction == null
                    ? null
                    : () {
                        HapticFeedback.lightImpact();
                        _close();
                        widget.onAction!();
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: NmSpace.xs),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.actionIcon != null) ...[
                        Icon(
                          widget.actionIcon,
                          size: 18,
                          color: NmTokens.textInverse,
                        ),
                        const SizedBox(height: 3),
                      ],
                      Text(
                        widget.actionLabel,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: NmTokens.textInverse,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // AnimatedContainer 放外层使 transform 同步偏移 GestureDetector 命中区，
          // 露出右侧操作区后点击操作按钮不会被卡片热区拦截。
          AnimatedContainer(
            duration: _dragging ? Duration.zero : NmTokens.motionFast,
            curve: NmTokens.easeStandard,
            transform: Matrix4.translationValues(_offset, 0, 0),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _offset < 0 ? _close : null,
              onHorizontalDragStart: _onDragStart,
              onHorizontalDragUpdate: _onDragUpdate,
              onHorizontalDragEnd: _onDragEnd,
              onHorizontalDragCancel: _onDragCancel,
              child: AbsorbPointer(
                absorbing: _offset < 0,
                child: widget.child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
