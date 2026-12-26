import 'package:flutter/material.dart';

import 'nm_theme.dart';
import 'nm_tokens.dart';

/// 区块状态视图。对应 H5 各页的 loading / empty / error 三态。
///
/// 关键约束（来自已下线的 H5 视觉规范）：
/// **失败不能让整块 UI 消失**。错误态必须保留结构骨架并提供重试，而不是把
/// 区块整个隐藏——历史上 JWT 过期时统计区永久消失，看起来像页面损坏。
class NmStateView extends StatelessWidget {
  const NmStateView._({
    required this.icon,
    required this.title,
    this.description,
    this.onRetry,
    this.retryLabel = '重试',
  });

  /// 加载中
  const NmStateView.loading({Key? key, String title = '加载中…'})
      : this._(icon: null, title: title);

  /// 空态：必须有解释，不能只留一行孤立文本。
  const NmStateView.empty({
    Key? key,
    required IconData icon,
    required String title,
    String? description,
  }) : this._(icon: icon, title: title, description: description);

  /// 错误态：必须可重试。
  const NmStateView.error({
    Key? key,
    required String title,
    String? description,
    required VoidCallback onRetry,
    String retryLabel = '重试',
  }) : this._(
          icon: Icons.error_outline,
          title: title,
          description: description,
          onRetry: onRetry,
          retryLabel: retryLabel,
        );

  final IconData? icon;
  final String title;
  final String? description;
  final VoidCallback? onRetry;
  final String retryLabel;

  bool get _isLoading => icon == null && onRetry == null;

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    // **居中要点**：Column 默认只在自身宽度内居中；若父级给出的是紧约束
    // （例如放在 Column/ListView 的子项里），列会收缩到内容宽度并靠左——
    // 表现为"图标和文字偏左，只有长文本才显得居中"。
    // `crossAxisAlignment: stretch` 让列撑满可用宽度，内部各元素再用
    // textAlign.center / Center 对齐，才能在各种父级下都真正居中。
    final c = context.nmColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (icon != null) ...[
            Center(child: Icon(icon, size: 32, color: c.inkPlaceholder)),
            const SizedBox(height: 12),
          ],
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.inkPrimary,
            ),
          ),
          if (description != null) ...[
            const SizedBox(height: 6),
            Text(
              description!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, height: 1.6, color: c.inkMuted),
            ),
          ],
          if (onRetry != null) ...[
            const SizedBox(height: 14),
            Center(
              child: TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 16),
                label: Text(retryLabel, style: const TextStyle(fontSize: 13)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 首屏概览卡（Signal Board / Source Health / Memory Index / Today Signal 的通用实现）。
///
/// 每页一个概览，承载该页最重要的计数与解释；**不使用虚构数字**——
/// 调用方必须自己保证数值来自真实接口，缺数据时传占位符。
class NmHeroCard extends StatelessWidget {
  const NmHeroCard({
    super.key,
    required this.kicker,
    required this.child,
    this.background,
    this.foreground,
    this.borderColor,
    this.flat = false,
  });

  final String kicker;
  final Widget child;
  final Color? background;
  final Color? foreground;
  final Color? borderColor;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    final fg = foreground ?? c.inkPrimary;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: NmTokens.motionEnter,
      curve: NmTokens.motionCurve,
      builder: (context, value, animatedChild) => Opacity(
        opacity: value,
        child: Transform.translate(offset: Offset(0, 10 * (1 - value)), child: animatedChild),
      ),
      child: AnimatedContainer(
        duration: NmTokens.motionBase,
        curve: NmTokens.motionCurve,
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 16),
        padding: const EdgeInsets.all(NmTokens.pagePaddingX),
        decoration: BoxDecoration(
          color: background ?? c.surfaceCard,
          borderRadius: BorderRadius.circular(flat ? NmTokens.radiusMd : NmTokens.radiusXl),
          border: Border.all(color: borderColor ?? c.borderHairline),
          boxShadow: flat ? const [] : NmTokens.shadowCard,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              kicker,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
                color: fg.withValues(alpha: 0.72),
              ),
            ),
            const SizedBox(height: 6),
            DefaultTextStyle.merge(
              style: TextStyle(color: fg),
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

/// 信息行（标签 + 值），用于概览卡内部。
class NmMetricRow extends StatelessWidget {
  const NmMetricRow({
    super.key,
    required this.label,
    required this.value,
    this.foreground,
  });

  final String label;
  final String value;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final fg = foreground ?? context.nmColors.inkPrimary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 11, color: fg.withValues(alpha: 0.75)),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// 连续列表行（历史页 / 群聊页的档案式列表）。以分隔线建立层级，不再叠卡片。
class NmListRow extends StatelessWidget {
  const NmListRow({
    super.key,
    required this.child,
    this.onTap,
    this.showDivider = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: child,
    );
    return Column(
      children: [
        if (onTap != null)
          InkWell(onTap: onTap, child: content)
        else
          content,
        if (showDivider) Divider(height: 1, color: context.nmColors.divider),
      ],
    );
  }
}

/// 类型 / 状态小标签。
class NmChip extends StatelessWidget {
  const NmChip({
    super.key,
    required this.label,
    this.color,
    this.selected = false,
    this.onTap,
  });

  final String label;
  final Color? color;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.nmColors;
    final c = color ?? colors.inkMuted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(NmTokens.radiusPill),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c : colors.surfaceCard,
          borderRadius: BorderRadius.circular(NmTokens.radiusPill),
          border: Border.all(color: selected ? c : colors.borderHairline),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? colors.inkInverse : colors.inkSecondary,
          ),
        ),
      ),
    );
  }
}
