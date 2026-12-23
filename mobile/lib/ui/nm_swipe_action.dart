import 'package:flutter/material.dart';

import 'nm_tokens.dart';

/// 左滑操作手势。复刻 H5 `composables/useSwipeAction.ts`。
///
/// **为什么要抽成组件**：H5 里同一套手势在首页任务、群聊会话、助理会话三处
/// 各写过一遍，阈值与阻尼逐渐分叉（-84 / -84 / -80）。抽出后差异做成参数，
/// 逻辑只保留一份。Flutter 侧同样如此——后续群聊与助理页要复用它。
///
/// 手势语义（逐条对齐 H5）：
/// - 只能向左滑（向右拖不出容器，位移钳到 0）。
/// - 超过阈值后，`withResistance` 为 true 时按 20% 继续增长（"拉到头"的手感）；
///   首页用 `withResistance: false`，直接钳在阈值。
/// - **已打开时改用"关闭拖拽"**：只允许回拉到 0，不允许继续左移。
///   `strictEquality` 决定"是否已打开"的判定用严格相等还是 `<=`。
/// - 松手后：滑过阈值的一半以上即吸附到打开态，否则回弹关闭。
///
/// 操作区在右侧固定 80px 宽（H5 `.swipe-action`）。
class NmSwipeAction extends StatefulWidget {
  const NmSwipeAction({
    super.key,
    required this.child,
    required this.actionLabel,
    this.actionColor = NmTokens.green500,
    this.onAction,
    this.threshold = -80,
    this.withResistance = false,
    this.strictEquality = true,
  });

  final Widget child;

  /// 操作区文案，例如「标记已处理」。
  final String actionLabel;
  final Color actionColor;

  /// 点击操作区时触发。
  final VoidCallback? onAction;

  /// 触发打开/关闭的位移阈值（负值）。
  final double threshold;

  /// 超出阈值后是否带阻尼。
  final bool withResistance;

  /// "已打开"的判定是否用严格相等。
  final bool strictEquality;

  @override
  State<NmSwipeAction> createState() => _NmSwipeActionState();
}

class _NmSwipeActionState extends State<NmSwipeAction> {
  /// 当前位移（<= 0）。
  double _offset = 0;
  double _startX = 0;
  bool _dragging = false;

  /// H5 `.swipe-action` 宽度 80px。
  static const double _actionWidth = 80;

  bool get _isOpen => widget.strictEquality
      ? _offset == widget.threshold
      : _offset <= widget.threshold;

  void _onDragStart(DragStartDetails d) {
    _startX = d.globalPosition.dx;
    setState(() => _dragging = true);
  }

  void _onDragUpdate(DragUpdateDetails d) {
    final deltaX = d.globalPosition.dx - _startX;
    setState(() {
      // 已打开时改判为"关闭拖拽"：只允许回拉到 0。
      if (_isOpen) {
        if (deltaX > 0) {
          _offset = (_offset + deltaX).clamp(widget.threshold, 0.0);
          return;
        }
      }
      // 正向位移不允许。
      if (deltaX > 0) {
        _offset = 0;
        return;
      }
      if (deltaX < widget.threshold) {
        _offset = widget.withResistance
            // 阻尼：超出阈值后按 20% 继续增长。
            ? widget.threshold + (deltaX - widget.threshold) * 0.2
            : widget.threshold;
        return;
      }
      _offset = deltaX;
    });
  }

  void _onDragEnd(DragEndDetails d) {
    setState(() {
      _dragging = false;
      // 滑过阈值一半即吸附打开（H5 `onTouchEnd` 的同一判定）。
      _offset = _offset < widget.threshold / 2 ? widget.threshold : 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(NmTokens.radiusMd),
      child: Stack(
        children: [
          // 操作区固定在右侧，被上层内容遮住，左滑后露出。
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: _actionWidth,
            child: Material(
              color: widget.actionColor,
              borderRadius: BorderRadius.circular(NmTokens.radiusMd),
              child: InkWell(
                onTap: widget.onAction == null
                    ? null
                    : () {
                        setState(() => _offset = 0);
                        widget.onAction!();
                      },
                child: Center(
                  child: Text(
                    widget.actionLabel,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: NmTokens.textInverse,
                    ),
                  ),
                ),
              ),
            ),
          ),
          GestureDetector(
            onHorizontalDragStart: _onDragStart,
            onHorizontalDragUpdate: _onDragUpdate,
            onHorizontalDragEnd: _onDragEnd,
            child: AnimatedContainer(
              // H5: transition 'transform 0.3s ease'，拖拽中不加过渡。
              duration: _dragging ? Duration.zero : NmTokens.motionBase,
              curve: Curves.easeOut,
              transform: Matrix4.translationValues(_offset, 0, 0),
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}
