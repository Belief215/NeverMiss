/// 语义徽章、提示条、虚线边框与底部说明卡组件。
library;

import 'package:flutter/material.dart';

import 'nm_theme.dart';
import 'nm_tokens.dart';

/// 安全显示 SnackBar：先确认当前树下存在 [Scaffold] 再派发，
/// 避免在无 Scaffold 页面（如登录页或独立组件测试）中触发 `_scaffolds.isNotEmpty` 断言。
void showNmSnackBar(
  BuildContext context,
  String message, {
  Duration duration = const Duration(seconds: 3),
}) {
  if (Scaffold.maybeOf(context) == null) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(content: Text(message), duration: duration),
  );
}

/// 语义徽章色调。
enum NmBadgeTone { neutral, brand, danger, warning, success }

/// 统一语义胶囊/标签组件，替代各页零散手写的计数角标与状态标签。
class NmBadge extends StatelessWidget {
  const NmBadge({
    super.key,
    required this.label,
    this.tone = NmBadgeTone.neutral,
    this.icon,
    this.showDot = false,
    this.compact = false,
  });

  final String label;
  final NmBadgeTone tone;
  final IconData? icon;
  final bool showDot;

  /// 紧凑圆角（8px）用于列表卡片内嵌时间/状态条；默认采用胶囊圆角。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    final (bg, border, fg) = switch (tone) {
      NmBadgeTone.neutral => (c.surfaceSubtle, c.borderHairline, c.inkSecondary),
      NmBadgeTone.brand => (c.brandSoft, c.brandBorder, c.brand),
      NmBadgeTone.danger => (c.dangerSoft, c.dangerBorder, c.danger),
      NmBadgeTone.warning => (c.warningSoft, c.warningBorder, c.warning),
      NmBadgeTone.success => (c.successSoft, c.successBorder, c.success),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? NmSpace.xs : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(
          compact ? NmTokens.radiusSm : NmTokens.radiusPill,
        ),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ] else if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: NmTextStyles.label.copyWith(
              fontSize: compact ? 11.5 : 12,
              color: fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// 提示条。`tone: error` 用于错误态。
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
    final c = context.nmColors;
    final isError = tone == NmNoticeTone.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(NmSpace.sm),
      decoration: BoxDecoration(
        color: isError ? c.dangerSoft : c.surfaceSubtle,
        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        border: Border.all(
          color: isError ? c.dangerBorder : c.borderHairline,
        ),
      ),
      child: DefaultTextStyle.merge(
        style: NmTextStyles.caption.copyWith(
          height: 1.6,
          color: isError ? c.danger : c.inkSecondary,
        ),
        child: child,
      ),
    );
  }
}

enum NmNoticeTone { info, error }

/// 虚线圆角边框。用 `CustomPainter` 精确绘制虚线段，不静默退化为实线。
class NmDashedBorder extends StatelessWidget {
  const NmDashedBorder({
    super.key,
    required this.child,
    this.color = const Color(0xFFE2E8F0),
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

/// 页面底部的轻说明横幅。
///
/// 全站共用同一套淡钴蓝渐白表面、发丝边框与 `radiusLg`（无阴影），
/// 仅通过 [accent] 与 [icon] 表达该页语义，避免多处拷贝逐渐漂移。
class NmInfoCard extends StatelessWidget {
  const NmInfoCard({
    super.key,
    required this.icon,
    required this.accent,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return Container(
      padding: const EdgeInsets.all(NmSpace.md),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.brandSoft, c.surfaceCard],
        ),
        border: Border.all(color: c.borderHairline),
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(NmTokens.radiusSm),
            ),
            child: Icon(icon, size: 17, color: accent),
          ),
          const SizedBox(width: NmSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: NmTextStyles.bodyStrong.copyWith(color: c.inkPrimary),
                ),
                const SizedBox(height: NmSpace.xxs),
                Text(
                  description,
                  style: NmTextStyles.caption.copyWith(
                    fontSize: 13,
                    height: 1.5,
                    color: c.inkSecondary,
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
