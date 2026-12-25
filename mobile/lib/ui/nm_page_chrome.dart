/// 页面骨架、页头、区块标题与扁平筛选项组件。
library;

import 'package:flutter/material.dart';

import 'nm_gestures.dart';
import 'nm_theme.dart';
import 'nm_tokens.dart';

/// 页面容器。内容列上限 480px 居中，左右内边距 16px，底部避让底栏。
///
/// 传入 [onRefresh] 时自动启用统一下拉刷新（[NmRefreshIndicator]）与
/// 始终可弹性回弹的滚动物理效果（[NmScrollPhysics.bouncingAlwaysScrollable]）。
class NmPage extends StatelessWidget {
  const NmPage({
    super.key,
    required this.child,
    this.center = false,
    this.scrollable = true,
    this.onRefresh,
  });

  final Widget child;

  /// 垂直居中（登录页使用）。
  final bool center;
  final bool scrollable;

  /// 下拉刷新回调；仅在 [scrollable] 为 true 时包裹 [NmRefreshIndicator]。
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    Widget content = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: NmTokens.pageMaxWidth),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          NmSpace.pageX,
          0,
          NmSpace.pageX,
          scrollable ? NmTokens.tabbarSpace : 0,
        ),
        child: child,
      ),
    );

    if (center) {
      content = Center(child: content);
    }

    // Material 祖先由本组件自行提供，不要求调用方套 Scaffold（登录页无 Scaffold）。
    Widget body = scrollable
        ? SingleChildScrollView(
            physics: onRefresh != null
                ? NmScrollPhysics.bouncingAlwaysScrollable
                : NmScrollPhysics.bouncing,
            child: content,
          )
        : content;

    if (scrollable && onRefresh != null) {
      body = NmRefreshIndicator(onRefresh: onRefresh!, child: body);
    }

    return Material(
      color: c.surfaceCanvas,
      child: SafeArea(
        child: ColoredBox(
          color: c.surfaceCanvas,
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
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      child;
}

/// 六页统一页头。字号/字重固定为 22px / 700（[NmTextStyles.pageTitle]），
/// 禁止调用处自行覆写字号，确保六页视觉基线严格一致。
class NmPageHeader extends StatelessWidget {
  const NmPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.eyebrow,
    this.trailing,
    this.actions,
    this.padding = const EdgeInsets.only(top: NmSpace.sm, bottom: NmSpace.md),
  });

  final String title;
  final String? subtitle;
  final Widget? icon;
  final String? eyebrow;

  /// 标题区右侧单个辅助组件（例如紧凑日期徽章或操作钮）。
  final Widget? trailing;

  /// 标题行右侧多个操作位（例如“开启新对话”）。
  final List<Widget>? actions;

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow != null) ...[
                  Text(
                    eyebrow!,
                    style: NmTextStyles.micro.copyWith(color: c.inkMuted),
                  ),
                  const SizedBox(height: NmSpace.xxs),
                ],
                Row(
                  children: [
                    if (icon != null) ...[
                      icon!,
                      const SizedBox(width: NmSpace.xs),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        style: NmTextStyles.pageTitle.copyWith(
                          color: c.inkPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (subtitle case final subtitleText?) ...[
                  const SizedBox(height: NmSpace.xxs),
                  Text(
                    subtitleText,
                    style: NmTextStyles.caption.copyWith(
                      fontSize: NmTokens.headerSubtitleSize,
                      color: c.inkMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: NmSpace.sm),
            trailing!,
          ],
          if (actions != null && actions!.isNotEmpty) ...[
            const SizedBox(width: NmSpace.xs),
            ...actions!,
          ],
        ],
      ),
    );
  }
}

/// 统一页面区块标题。
class NmSectionHeader extends StatelessWidget {
  const NmSectionHeader({
    super.key,
    required this.title,
    this.icon,
    this.trailing,
    this.accent,
    this.padding = const EdgeInsets.only(bottom: NmSpace.sm),
  });

  final String title;
  final IconData? icon;
  final Widget? trailing;
  final Color? accent;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return Padding(
      padding: padding,
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: accent ?? c.inkSecondary),
            const SizedBox(width: NmSpace.xs),
          ],
          Expanded(
            child: Text(
              title,
              style: NmTextStyles.sectionTitle.copyWith(color: c.inkPrimary),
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
    final c = context.nmColors;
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
          style: NmTextStyles.label.copyWith(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? color : c.inkMuted,
          ),
        ),
      ),
    );
  }
}
