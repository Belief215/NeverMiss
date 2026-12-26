part of 'groups_page.dart';

extension _GroupsCardWidgets on _GroupsPageState {
  /// 群组卡（M4-2b：统一 `NmCard` 16px 圆角 + 全局主题 Switch；保留第三方平台品牌识别色）。
  Widget _groupCard(Map<String, dynamic> group, {required bool isActive}) {
    final c = context.nmColors;
    final id = '${group['id']}';
    final config = platformConfigOf(group['platform']);
    final description = '${group['description'] ?? ''}';
    final ownerName = '${group['ownerName'] ?? ''}'.trim();
    final members = group['members'];
    final expanded = _expanded.contains(id);
    final updating = _updating.contains(id);

    return Opacity(
      opacity: isActive ? 1 : 0.72,
      child: NmCard(
        margin: const EdgeInsets.only(bottom: NmSpace.sm),
        padding: const EdgeInsets.all(NmSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 第三方平台图标块（DESIGN_SYSTEM §2.4 允许保留外部平台品牌色）
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: config.gradient,
                    ),
                    borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                  ),
                  child: Icon(
                    config.icon,
                    size: 20,
                    color: NmTokens.textInverse,
                  ),
                ),
                const SizedBox(width: NmSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${group['name']}',
                        style: NmTextStyles.cardTitle.copyWith(
                          color: c.inkPrimary,
                        ),
                      ),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: NmSpace.xxs),
                        Text(
                          description,
                          style: NmTextStyles.body.copyWith(
                            fontSize: 13,
                            height: 1.5,
                            color: c.inkSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: NmSpace.xs),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: NmSpace.sm,
                        runSpacing: 6,
                        children: [
                          _platformBadge(config),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.people_outline_rounded,
                                size: 13,
                                color: c.inkMuted,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                members is int ? '$members 人' : '成员数 --',
                                style: NmTextStyles.caption.copyWith(
                                  color: c.inkMuted,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                          // 平台群聊的群主；未同步到时整项不渲染（groups_owner_test 守门）。
                          if (ownerName.isNotEmpty)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.workspace_premium_outlined,
                                  size: 13,
                                  color: c.warning,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  '群主 $ownerName',
                                  style: NmTextStyles.caption.copyWith(
                                    fontWeight: FontWeight.w500,
                                    color: c.warning,
                                  ),
                                ),
                              ],
                            ),
                          if (isActive)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.badge_outlined,
                                  size: 13,
                                  color: c.inkMuted,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '${group['sourceLabel']}',
                                  style: NmTextStyles.caption.copyWith(
                                    color: c.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: NmSpace.xs),
                // 复用 NmTheme.light().switchTheme（品牌钴蓝），退役局部 0.8x 绿开关
                Switch(
                  value: group['monitoringEnabled'] == true,
                  onChanged: updating ? null : (_) => _toggleMonitoring(group),
                ),
              ],
            ),
            if (isActive) ...[
              NmPressable(
                onTap: () => _toggleDetails(id),
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: NmTokens.touchTarget,
                  ),
                  margin: const EdgeInsets.only(top: NmSpace.sm),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: c.divider)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          expanded ? '收起来源信息' : '来源信息',
                          style: NmTextStyles.caption.copyWith(
                            color: c.inkMuted,
                          ),
                        ),
                      ),
                      AnimatedRotation(
                        turns: expanded ? 0.25 : 0,
                        duration: NmTokens.motionFast,
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: c.inkPlaceholder,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (expanded) _innerStats(group),
            ],
          ],
        ),
      ),
    );
  }

  /// 第三方平台徽章（保留平台品牌识别色）。
  Widget _platformBadge(PlatformConfig config) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: config.badgeBackground,
        border: Border.all(color: config.badgeBorder),
        borderRadius: BorderRadius.circular(NmTokens.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(config.icon, size: 12, color: NmTokens.textInverse),
          const SizedBox(width: 5),
          Text(
            config.name,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: NmTokens.textInverse,
            ),
          ),
        ],
      ),
    );
  }

  /// 来源内部统计：null 显示 `--`，0 为有效数据。
  Widget _innerStats(Map<String, dynamic> group) {
    final c = context.nmColors;
    return Container(
      margin: const EdgeInsets.only(top: NmSpace.xs),
      padding: const EdgeInsets.only(top: NmSpace.sm),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.divider)),
      ),
      child: Row(
        children: [
          _statCol('日均消息', group['dailyMessageCount']),
          _statCol('提取任务', group['extractedTaskCount']),
          _statCol('关键提醒', group['prioritySignalCount']),
        ],
      ),
    );
  }

  Widget _statCol(String label, Object? value) {
    final c = context.nmColors;
    return Expanded(
      child: Column(
        children: [
          Text(
            value is int ? '$value' : '--',
            style: NmTextStyles.metric.copyWith(
              fontSize: 18,
              color: c.inkPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: NmTextStyles.caption.copyWith(color: c.inkMuted),
          ),
        ],
      ),
    );
  }

  /// 平台分布卡。
  Widget _distributionCard() {
    final rows = _distribution;
    if (rows.isEmpty) return const SizedBox.shrink();
    final c = context.nmColors;
    final total = _groups.isEmpty ? 1 : _groups.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NmSectionHeader(
          title: '平台分布',
          icon: Icons.bar_chart_rounded,
          accent: c.brand,
          trailing: NmBadge(
            label: '${_groups.length} 个总计',
            tone: NmBadgeTone.neutral,
            compact: true,
          ),
        ),
        NmCard(
          padding: const EdgeInsets.all(NmSpace.md),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: i == rows.length - 1 ? 0 : NmSpace.sm,
                  ),
                  child: _distRow(rows[i].config, rows[i].count, total),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _distRow(PlatformConfig config, int count, int total) {
    final c = context.nmColors;
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: config.tagColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(NmTokens.radiusSm),
          ),
          child: Icon(config.icon, size: 14, color: config.tagColor),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 72,
          child: Text(
            config.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: NmTextStyles.bodyStrong.copyWith(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: c.inkPrimary,
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(NmTokens.radiusPill),
            child: Container(
              height: 8,
              color: c.surfaceSubtle,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: (count / total).clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: config.gradient),
                    borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: NmSpace.xs),
        SizedBox(
          width: 44,
          child: Text(
            '$count 个',
            textAlign: TextAlign.right,
            style: NmTextStyles.caption.copyWith(
              color: c.inkSecondary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
