/// 页面骨架、页头、区块标题与扁平筛选项组件。
library;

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
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      child;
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
