part of 'groups_page.dart';

extension _GroupsCardWidgets on _GroupsPageState {
  /// 群组卡。
  ///
  /// 取值以 `workspace.scss` 的**全局覆盖**为准：
  /// `.groups-page .group-card { border-radius: var(--nm-radius-sm);
  /// box-shadow: none; }`——即**小圆角、无阴影**，而不是组件内写的
  /// 16px 圆角 + 阴影。
  Widget _groupCard(Map<String, dynamic> group, {required bool isActive}) {
    final id = '${group['id']}';
    final config = platformConfigOf(group['platform']);
    final description = '${group['description'] ?? ''}';
    final members = group['members'];
    final expanded = _expanded.contains(id);
    final updating = _updating.contains(id);

    return Opacity(
      // `.card-inactive { opacity: .72 }`
      opacity: isActive ? 1 : 0.72,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: NmTokens.bgCard,
          border: Border.all(color: NmTokens.borderSoft),
          borderRadius: BorderRadius.circular(NmTokens.radiusSm),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // `.group-icon`：48×48、14 圆角、平台渐变底。
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: config.gradient,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(config.icon, size: 20, color: NmTokens.textInverse),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${group['name']}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: NmTokens.textPrimary,
                        ),
                      ),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          description,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: NmTokens.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      // 标签行：平台徽章 + 成员数 + 群主 + 来源身份。
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _platformBadge(config),
                          Text(
                            members is int ? '$members 人' : '成员数 --',
                            style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                          ),
                          // 群主：这是**平台群聊**的群主，不是 NeverMiss 账号，
                          // 所以放在群聊卡片上，而不是设置页的账号区。
                          // 未同步到群主时整项不渲染（不显示「未知」占位）。
                          //
                          // 这里再判一次空串：缓存恢复路径（`_restoreFromCache`）
                          // 直接取缓存里的 Map，不经过 `_toGroup`，所以不能只依赖
                          // 映射时的 trim。
                          if ('${group['ownerName'] ?? ''}'.trim().isNotEmpty) ...[
                            const Text('•',
                                style: TextStyle(fontSize: 12, color: NmTokens.textMuted)),
                            const Icon(Icons.workspace_premium_outlined,
                                size: 13, color: NmTokens.orange700),
                            const SizedBox(width: 2),
                            Text(
                              '群主 ${group['ownerName']}',
                              style: const TextStyle(
                                  fontSize: 12, color: NmTokens.orange700),
                            ),
                          ],
                          // 「•」与身份只在「正在接收」显示（H5 的 compact 变体没有）。
                          if (isActive) ...[
                            const Text('•',
                                style: TextStyle(fontSize: 12, color: NmTokens.textMuted)),
                            Text(
                              '${group['sourceLabel']}',
                              style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // H5 开关用绿色（`color="var(--green-500)"`）并 `scale(0.8)`。
                //
                // 必须用 thumbColor / trackColor（WidgetStateProperty）：
                // 应用主题是 `ColorScheme.fromSeed`，它会覆盖
                // `activeThumbColor` / `activeTrackColor`——设置页已实测过
                // 这个坑（开关会渲染成主题推导色而非指定色）。
                Transform.scale(
                  scale: 0.8,
                  child: Switch(
                    value: group['monitoringEnabled'] == true,
                    onChanged: updating ? null : (_) => _toggleMonitoring(group),
                    thumbColor: WidgetStateProperty.resolveWith(
                      (states) => NmTokens.bgCard,
                    ),
                    trackColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? NmTokens.green500
                          : NmTokens.gray200,
                    ),
                    trackOutlineColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? NmTokens.green500
                          : NmTokens.gray200,
                    ),
                  ),
                ),
              ],
            ),
            // 「来源信息」折叠区只在「正在接收」分组显示（H5 同）。
            if (isActive) ...[
              NmPressable(
                onTap: () => _toggleDetails(id),
                child: Container(
                  constraints: const BoxConstraints(minHeight: NmTokens.touchTarget),
                  margin: const EdgeInsets.only(top: 12),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: NmTokens.borderSoft)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          expanded ? '收起来源信息' : '来源信息',
                          style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                        ),
                      ),
                      AnimatedRotation(
                        // `.source-chevron-open { transform: rotate(90deg) }`
                        turns: expanded ? 0.25 : 0,
                        duration: NmTokens.motionFast,
                        child: const Icon(Icons.chevron_right,
                            size: 16, color: NmTokens.textMuted),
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

  /// 平台徽章。`.badge-platform`：平台色实底 + 白色图标与文字。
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
          const SizedBox(width: 6),
          Text(
            config.name,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: NmTokens.textInverse,
            ),
          ),
        ],
      ),
    );
  }

  /// 来源内部统计。
  ///
  /// 按全局覆盖实现：`.groups-page .inner-stats` 把组件内的灰底圆角改成了
  /// **透明底 + 无圆角 + 仅上边框**。
  Widget _innerStats(Map<String, dynamic> group) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: NmTokens.borderSoft)),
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
    return Expanded(
      child: Column(
        children: [
          Text(
            // H5 `formatCount`：null 显示 `--`。0 是有效数据，两者含义不同。
            value is int ? '$value' : '--',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: NmTokens.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: NmTokens.textSecondary),
          ),
        ],
      ),
    );
  }

  /// 平台分布。
  ///
  /// 全局覆盖把它从卡片改成**透明 + 仅上边框**：
  /// `.groups-page .dist-card { padding: 16px 0; border: 0;
  /// border-top: 1px solid var(--nm-divider); }`
  Widget _distributionCard() {
    final rows = _distribution;
    if (rows.isEmpty) return const SizedBox.shrink();
    final total = _groups.isEmpty ? 1 : _groups.length;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: NmTokens.divider)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '平台分布',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: NmTokens.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          for (final row in rows) _distRow(row.config, row.count, total),
        ],
      ),
    );
  }

  Widget _distRow(PlatformConfig config, int count, int total) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              // H5 用 `${tagColor}1A`（约 10% 不透明度）做浅底。
              color: config.tagColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(NmTokens.radiusSm),
            ),
            child: Icon(config.icon, size: 14, color: config.tagColor),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 76,
            child: Text(
              config.name,
              style: const TextStyle(fontSize: 14, color: NmTokens.gray700),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(NmTokens.radiusPill),
              child: Container(
                height: 8,
                color: NmTokens.gray200,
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
          const SizedBox(width: 8),
          SizedBox(
            width: 44,
            child: Text(
              '$count 个',
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 12, color: NmTokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
