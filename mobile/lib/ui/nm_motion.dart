/// 交互反馈与数据动效。
///
/// **为什么这里没有 H5 的入场动画**（`nm-motion-rise` / `card-entrance` /
/// `nm-motion-list` / `nm-motion-fade` 等）：
///
/// 这些类在 H5 里是块级元素的 CSS `animation`，与文档流天然契合。搬到 Flutter
/// 有两个实际问题：
/// 1. **约束耦合**：`Opacity` + `Transform` 包裹会让子元素脱离父级的 stretch
///    约束，宽度塌陷（实测 358px 的区块塌成 42px）；`Row` 的
///    `CrossAxisAlignment.stretch` 在无界高度下还会直接抛断言，导致整块不渲染。
/// 2. **不匹配平台习惯**：原生 App 的页面切换已有系统级过渡，再叠一层
///    "每块内容依次淡入上浮"会显得拖沓。
///
/// 经维护者决定：**移除入场动画**，交由平台自身的页面过渡承担。
/// 保留的是**有信息含义的动效**（数字跳动、加载脉冲）与**交互反馈**（按压）。
library;

import 'package:flutter/material.dart';

import 'nm_tokens.dart';

/// 可按压反馈。
///
/// - 默认：按下 scale 0.95（对应 H5 `.nm-pressable`）
/// - [soft]：按下 scale 0.98 + 透明度 0.88（对应 H5 `.nm-pressable-soft`）
///
/// 这是**交互反馈**而非入场动画：随手指即时发生，不依赖页面挂载时机。
class NmPressable extends StatefulWidget {
  const NmPressable({
    super.key,
    required this.child,
    this.onTap,
    this.soft = false,
  });

  final Widget child;
  final VoidCallback? onTap;

  /// true = soft 变体（0.98 + 0.88 透明度）。
  final bool soft;

  @override
  State<NmPressable> createState() => _NmPressableState();
}

class _NmPressableState extends State<NmPressable> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scale = widget.soft ? 0.98 : 0.95;
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _pressed = true),
      onTapUp: widget.onTap == null ? null : (_) => setState(() => _pressed = false),
      onTapCancel: widget.onTap == null ? null : () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? scale : 1,
        duration: NmTokens.motionFast,
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _pressed && widget.soft ? 0.88 : 1,
          duration: NmTokens.motionFast,
          child: widget.child,
        ),
      ),
    );
  }
}

/// 数字跳动。对应 H5 `AIInsightsCenter.vue` 的 `animateStats`：
/// **1000ms、30 帧线性插值**。
///
/// 与"入场动画"性质不同：它表达**数据正在统计出来**，有信息含义，
/// 因此保留。两个关键点（均有测试固定）：
/// - **首次加载从 0 爬到目标值**。若起点也设成目标值，数字会直接显示最终
///   结果，动画等于没做。
/// - **后续变化从当前显示值过渡**，而不是闪回 0——刷新统计时那会明显闪烁。
class NmAnimatedNumber extends StatefulWidget {
  const NmAnimatedNumber({
    super.key,
    required this.value,
    this.style,
    this.duration = const Duration(milliseconds: 1000),
  });

  final int value;
  final TextStyle? style;

  /// 动画时长。默认 1000ms（首页 / 洞察页）；群聊页 H5 用 **900ms**，
  /// 这个差异是刻意的，通过该参数保留。
  final Duration duration;

  @override
  State<NmAnimatedNumber> createState() => _NmAnimatedNumberState();
}

class _NmAnimatedNumberState extends State<NmAnimatedNumber>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  int _from = 0;
  int _to = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    // 首次加载：0 → 目标值。
    //
    // 这里直接启动即可：主壳层采用 H5 的 `v-if` 语义（切页销毁重建），
    // 因此组件挂载的那一刻就是页面可见的那一刻，不存在"在后台跑完"的问题。
    _from = 0;
    _to = widget.value;
    if (_to != 0) _controller.forward();
  }

  @override
  void didUpdateWidget(covariant NmAnimatedNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      // 从**当前显示值**起步，避免闪回 0。
      _from = _displayed;
      _to = widget.value;
      _controller
        ..reset()
        ..forward();
    }
  }

  int get _displayed {
    final t = _controller.value;
    if (t >= 1) return _to;
    // 线性插值 + 向下取整，与 H5 的 Math.floor 一致。
    return _from + ((_to - _from) * t).floor();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Text('$_displayed', style: widget.style),
    );
  }
}

/// 呼吸脉冲。对应 H5 `.pulse-breath`：1.5s 循环，opacity 0.6 ↔ 1。
///
/// 保留是因为它表达**"正在加载"的持续状态**，不是一次性入场。
class NmPulseBreath extends StatefulWidget {
  const NmPulseBreath({super.key, required this.child});

  final Widget child;

  @override
  State<NmPulseBreath> createState() => _NmPulseBreathState();
}

class _NmPulseBreathState extends State<NmPulseBreath>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.6, end: 1).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: widget.child,
    );
  }
}
