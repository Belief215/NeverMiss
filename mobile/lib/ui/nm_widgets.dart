import 'package:flutter/material.dart';

import 'nm_tokens.dart';

/// 页面容器。对应 H5 的 `.workspace-page .container`：
/// 内容列上限 480px 居中，左右内边距 16px，底部避让底栏。
class NmPage extends StatelessWidget {
  const NmPage({
    super.key,
    required this.child,
    this.center = false,
    this.scrollable = true,
  });

  final Widget child;

  /// 垂直居中（登录页使用，对应 `NmPage center`）。
  final bool center;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    Widget content = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: NmTokens.pageMaxWidth),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          NmTokens.pagePaddingX,
          0,
          NmTokens.pagePaddingX,
          scrollable ? NmTokens.tabbarSpace : 0,
        ),
        child: child,
      ),
    );

    if (center) {
      content = Center(child: content);
    }

    // Material 祖先由本组件自己提供，**不要求调用方套 Scaffold**。
    // 原因：`NmField` 内部是 `TextField`，而 Material 组件（TextField /
    // InkWell / Switch 等）都要求树上有 Material 祖先，否则抛
    // "No Material widget found"。登录页不经过工作台的 Scaffold，正是
    // 因此崩在真机上——而模拟器集成测试直接注入登录态、跳过登录页，
    // 所以没有暴露。把 Material 放在这个共用容器里，所有页面都安全。
    final body = scrollable
        ? SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: content,
          )
        : content;

    return Material(
      color: NmTokens.bgPage,
      child: SafeArea(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFF8FAFC), NmTokens.bgPage],
            ),
          ),
          child: ScrollConfiguration(
            behavior: const _NmScrollBehavior(),
            child: body,
          ),
        ),
      ),
    );
  }
}

class _NmScrollBehavior extends ScrollBehavior {
  const _NmScrollBehavior();

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}

/// 统一页头。字号/字重固定为 21px / 700 —— 与 H5 的
/// `.workspace-page .page-title` 同一来源，**不要在调用处覆盖**，
/// 否则两端会重新分叉（历史上正是这样漂移成 20/24px 混用）。
class NmPageHeader extends StatelessWidget {
  const NmPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.eyebrow,
    this.actions,
  });

  final String title;
  final String? subtitle;
  final Widget? icon;
  final String? eyebrow;

  /// 标题行右侧的操作位（例如“开启新对话”）。
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null) ...[
            Text(
              eyebrow!,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: NmTokens.textMuted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Row(
            children: [
              if (icon != null) ...[
                icon!,
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: NmTokens.headerTitleSize,
                    fontWeight: NmTokens.headerTitleWeight,
                    color: NmTokens.textPrimary,
                  ),
                ),
              ),
              ...?actions,
            ],
          ),
          if (subtitle case final subtitleText?) ...[
            const SizedBox(height: 4),
            Padding(
              padding: EdgeInsets.only(left: icon != null ? 32 : 0),
              child: Text(
                subtitleText,
                style: const TextStyle(
                  fontSize: NmTokens.headerSubtitleSize,
                  color: NmTokens.textMuted,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 白底抬升卡片。对应 `.nm-surface` / `--nm-shadow-card`。
class NmCard extends StatelessWidget {
  const NmCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NmTokens.bgCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        border: Border.all(color: NmTokens.borderSoft),
        boxShadow: NmTokens.shadowCard,
      ),
      child: child,
    );
  }
}

/// 页面区块标题。用图标、标题和辅助信息建立层级，避免每个页面重复造一套。
class NmSectionHeader extends StatelessWidget {
  const NmSectionHeader({
    super.key,
    required this.title,
    this.icon,
    this.trailing,
    this.accent = NmTokens.textPrimary,
  });

  final String title;
  final IconData? icon;
  final Widget? trailing;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: accent),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: NmTokens.textPrimary,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// 扁平筛选项，用于历史页这类连续工具栏，不产生胶囊堆叠。
class NmFilterOption extends StatelessWidget {
  const NmFilterOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.color = NmTokens.primary,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(NmTokens.radiusXs),
      child: AnimatedContainer(
        duration: NmTokens.motionFast,
        curve: NmTokens.motionCurve,
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? color : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? color : NmTokens.textMuted,
          ),
        ),
      ),
    );
  }
}

/// 主操作按钮。对应 `NmButton`；最小触控高度 44px。
class NmButton extends StatelessWidget {
  const NmButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.trailing,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || loading;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: disabled ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: NmTokens.primary,
          disabledBackgroundColor: NmTokens.primary.withValues(alpha: 0.45),
          foregroundColor: NmTokens.textInverse,
          disabledForegroundColor: NmTokens.textInverse,
          minimumSize: const Size.fromHeight(NmTokens.touchTarget),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            if (trailing != null) ...[const SizedBox(width: 6), trailing!],
          ],
        ),
      ),
    );
  }
}

/// 文本输入。对应 `NmField`。
class NmField extends StatelessWidget {
  const NmField({
    super.key,
    required this.controller,
    this.hintText,
    this.keyboardType,
    this.maxLength,
    this.prefixIcon,
    this.onChanged,
  });

  final TextEditingController controller;
  final String? hintText;
  final TextInputType? keyboardType;
  final int? maxLength;
  final Widget? prefixIcon;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLength: maxLength,
      onChanged: onChanged,
      style: const TextStyle(fontSize: 16, color: NmTokens.textPrimary),
      decoration: InputDecoration(
        counterText: '',
        hintText: hintText,
        hintStyle: const TextStyle(
          fontSize: 15,
          color: NmTokens.textPlaceholder,
        ),
        prefixIcon: prefixIcon,
        filled: true,
        fillColor: NmTokens.bgSoft,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          borderSide: const BorderSide(color: NmTokens.borderSoft),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          borderSide: const BorderSide(color: NmTokens.borderSoft),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          borderSide: const BorderSide(color: NmTokens.primary),
        ),
      ),
    );
  }
}

/// 提示条。对应 `NmNotice`，`tone: error` 用于错误态。
class NmNotice extends StatelessWidget {
  const NmNotice({
    super.key,
    required this.child,
    this.tone = NmNoticeTone.info,
  });

  final Widget child;
  final NmNoticeTone tone;

  @override
  Widget build(BuildContext context) {
    final isError = tone == NmNoticeTone.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        // 错误用红，普通提示用中性表面；两者都取自 token。
        color: isError ? NmTokens.red50 : NmTokens.bgSoft,
        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        border: Border.all(
          color: isError ? NmTokens.red100 : NmTokens.borderSoft,
        ),
      ),
      child: DefaultTextStyle(
        style: TextStyle(
          fontSize: 12,
          height: 1.6,
          color: isError ? NmTokens.red600 : NmTokens.textSecondary,
        ),
        child: child,
      ),
    );
  }
}

enum NmNoticeTone { info, error }

/// 虚线圆角边框。H5 用 `border: 1px dashed`，Flutter 没有等价能力，
/// 因此用 `CustomPainter` 绘制——**不能静默退化成实线**，否则与 H5 视觉不一致。
class NmDashedBorder extends StatelessWidget {
  const NmDashedBorder({
    super.key,
    required this.child,
    this.color = const Color(0xFFE5E7EB),
    this.radius = 12,
    this.dashLength = 4,
    this.gapLength = 4,
    this.strokeWidth = 1,
  });

  final Widget child;
  final Color color;
  final double radius;
  final double dashLength;
  final double gapLength;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(
        color: color,
        radius: radius,
        dashLength: dashLength,
        gapLength: gapLength,
        strokeWidth: strokeWidth,
      ),
      child: child,
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({
    required this.color,
    required this.radius,
    required this.dashLength,
    required this.gapLength,
    required this.strokeWidth,
  });

  final Color color;
  final double radius;
  final double dashLength;
  final double gapLength;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);

    // 沿圆角矩形路径按「实线段 + 间隔」交替推进。
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashLength).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter old) =>
      old.color != color ||
      old.radius != radius ||
      old.dashLength != dashLength ||
      old.gapLength != gapLength ||
      old.strokeWidth != strokeWidth;
}

/// 页面底部的说明卡（信息横幅）。
///
/// 首页、洞察页、设置页三处在 H5 里共用同一个渐变 token
/// （`--nm-gradient-info-soft: linear-gradient(135deg, blue-50, #f8fafc)`），
/// 只是图标与强调色不同。抽成共用组件，使"样式同步"是结构性的，
/// 而不是三份各自维护、日后互相漂移的拷贝。
class NmInfoCard extends StatelessWidget {
  const NmInfoCard({
    super.key,
    required this.icon,
    required this.accent,
    required this.title,
    required this.description,
  });

  final IconData icon;

  /// 图标颜色。渐变底三处一致，只在这里区分页面主题。
  final Color accent;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [NmTokens.blue50, NmTokens.bgCard],
        ),
        border: Border.all(color: NmTokens.borderSoft),
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: NmTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: NmTokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
