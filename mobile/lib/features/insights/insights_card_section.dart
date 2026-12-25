part of 'insights_page.dart';

extension _InsightsCardSection on _InsightsPageState {
  /// 洞察信号卡片（M4-2a：克制白卡 + 语义柔和图标槽 + 品牌钴蓝交互条）。
  Widget _insightCard(ExtractedItem task) {
    final c = context.nmColors;
    final hasReasoning = task.aiReasoning.trim().isNotEmpty;
    final expanded = _isExpanded(task);
    final busy = _archiving.contains('${task.id}');
    final tags = _parseTags(task.tag);
    final pct = (task.importancePercentage ?? 0).clamp(0, 100);
    final tone = _importanceTone(c, pct);

    return Container(
      decoration: BoxDecoration(
        color: c.surfaceCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        border: Border.all(color: c.borderHairline),
        boxShadow: NmTokens.shadowSubtle,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(NmSpace.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: tone.bg,
                    borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                  ),
                  child: Icon(_taskTypeIcon(task.itemType), size: 18, color: tone.fg),
                ),
                const SizedBox(width: NmSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (tags.isNotEmpty) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final t in tags)
                              NmBadge(
                                label: t,
                                tone: NmBadgeTone.neutral,
                                compact: true,
                              ),
                          ],
                        ),
                        const SizedBox(height: NmSpace.xs),
                      ],
                      Text(
                        task.title.isEmpty ? '未命名洞察' : task.title,
                        style: NmTextStyles.cardTitle.copyWith(
                          color: c.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: NmSpace.xs),
                      Wrap(
                        spacing: NmSpace.sm,
                        runSpacing: 6,
                        children: [
                          _metaItem(
                            Icons.schedule,
                            _formatTime(task.taskCreationTime ?? task.createdAt),
                          ),
                          _metaItem(
                            Icons.chat_bubble_outline,
                            '${task.msgCount ?? 0} 条消息',
                          ),
                          if ((task.fileCount ?? 0) > 0)
                            _metaItem(
                              Icons.attach_file,
                              '${task.fileCount} 个文件',
                            ),
                        ],
                      ),
                      const SizedBox(height: NmSpace.xs),
                      Row(
                        children: [
                          _platformBadge(context, task.platformType),
                          const SizedBox(width: NmSpace.xs),
                          Expanded(
                            child: Text(
                              task.groupName.isEmpty ? '未知群聊' : task.groupName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: NmTextStyles.caption.copyWith(
                                fontSize: 13,
                                color: c.inkSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(
                            'AI 重要度',
                            style: NmTextStyles.caption.copyWith(
                              color: c.inkMuted,
                            ),
                          ),
                          const SizedBox(width: NmSpace.xs),
                          Expanded(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 120),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                                child: Container(
                                  height: 6,
                                  color: c.surfaceSubtle,
                                  child: FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: pct / 100,
                                    child: Container(color: tone.fg),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: NmSpace.xs),
                          Text(
                            '$pct%',
                            style: NmTextStyles.label.copyWith(
                              color: tone.fg,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (hasReasoning) ...[
            Divider(height: 1, color: c.divider),
            InkWell(
              onTap: () => _toggleExpanded(task),
              child: Container(
                constraints: const BoxConstraints(minHeight: NmTokens.touchTarget),
                padding: const EdgeInsets.symmetric(horizontal: NmSpace.md),
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome, size: 15, color: c.brand),
                    const SizedBox(width: 6),
                    Text(
                      '分析依据',
                      style: NmTextStyles.bodyStrong.copyWith(
                        fontSize: 13,
                        color: c.brand,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      size: 18,
                      color: c.brand,
                    ),
                  ],
                ),
              ),
            ),
            if (expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NmSpace.md,
                  0,
                  NmSpace.md,
                  NmSpace.sm,
                ),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(NmSpace.sm),
                  decoration: BoxDecoration(
                    color: c.brandSoft,
                    border: Border.all(color: c.brandBorder),
                    borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '推荐理由',
                        style: NmTextStyles.label.copyWith(color: c.brandStrong),
                      ),
                      const SizedBox(height: NmSpace.xxs),
                      Text(
                        task.aiReasoning.isEmpty ? '暂无分析说明' : task.aiReasoning,
                        style: NmTextStyles.body.copyWith(
                          fontSize: 13,
                          height: 1.55,
                          color: c.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: NmSpace.md,
              vertical: NmSpace.sm,
            ),
            decoration: BoxDecoration(
              color: c.surfaceSubtle.withValues(alpha: 0.65),
              border: Border(top: BorderSide(color: c.divider)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openDetail(task),
                    icon: Icon(
                      Icons.forum_outlined,
                      size: 15,
                      color: c.inkSecondary,
                    ),
                    label: Text(
                      '原文',
                      style: NmTextStyles.label.copyWith(color: c.inkSecondary),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: c.surfaceCard,
                      side: BorderSide(color: c.borderHairline),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                      ),
                      minimumSize: const Size.fromHeight(NmTokens.touchTarget),
                    ),
                  ),
                ),
                const SizedBox(width: NmSpace.xs),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: busy ? null : () => _archive(task),
                    icon: Icon(Icons.check_rounded, size: 16, color: c.inkInverse),
                    label: Text(
                      busy ? '处理中...' : '标记处理',
                      style: NmTextStyles.label.copyWith(color: c.inkInverse),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.brand,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                      ),
                      minimumSize: const Size.fromHeight(NmTokens.touchTarget),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaItem(IconData icon, String text) {
    final c = context.nmColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: c.inkMuted),
        const SizedBox(width: 4),
        Text(
          text,
          style: NmTextStyles.caption.copyWith(
            color: c.inkMuted,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
