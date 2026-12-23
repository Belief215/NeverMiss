/// 提示条、虚线边框与底部说明卡组件。
library;

import 'package:flutter/material.dart';

import 'nm_tokens.dart';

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
