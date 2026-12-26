part of 'insights_page.dart';

extension _InsightsCardSection on _InsightsPageState {
  /// 洞察信号卡片（M4-2b 精简：标记处理统一由左滑 `NmSwipeAction` 与详情抽屉承接，
  /// 卡片底部收敛为单行轻操作条，去除冗余双按钮灰底栏）。
  Widget _insightCard(ExtractedItem task) {
    final c = context.nmColors;
    final hasReasoning = task.aiReasoning.trim().isNotEmpty;
    final expanded = _isExpanded(task);
    final busy = _archiving.contains('${task.id}');
    final tags = _parseTags(task.tag);
    final pct = (task.importancePercentage ?? 0).clamp(0, 100);
    final tone = _importanceTone(c, pct);

    return Opacity(
      opacity: busy ? 0.55 : 1,
      child: Container(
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
            InkWell(
              onTap: () => _openDetail(task),
              child: Padding(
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
                    child: Icon(
                      _taskTypeIcon(task.itemType),
                      size: 18,
                      color: tone.fg,
                    ),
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
                              _formatTime(
                                task.taskCreationTime ?? task.createdAt,
                              ),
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
                                task.groupName.isEmpty
                                    ? '未知群聊'
                                    : task.groupName,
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
                                  borderRadius: BorderRadius.circular(
                                    NmTokens.radiusPill,
                                  ),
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
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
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
            ),
            Divider(height: 1, color: c.divider),
            if (hasReasoning)
              _splitFooter(task, expanded: expanded)
            else
              _contextOnlyFooter(task),
            if (hasReasoning && expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NmSpace.md,
                  0,
                  NmSpace.md,
                  NmSpace.md,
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
                        style: NmTextStyles.label.copyWith(
                          color: c.brandStrong,
                        ),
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
        ),
      ),
    );
  }

  /// 单行轻操作条：左侧展开「分析依据」，右侧打开「查看原文」。
  Widget _splitFooter(ExtractedItem task, {required bool expanded}) {
    final c = context.nmColors;
    return IntrinsicHeight(
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _toggleExpanded(task),
              child: Container(
                constraints: const BoxConstraints(
                  minHeight: NmTokens.touchTarget,
                ),
                padding: const EdgeInsets.symmetric(horizontal: NmSpace.sm),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.auto_awesome, size: 15, color: c.brand),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '分析依据',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NmTextStyles.bodyStrong.copyWith(
                          fontSize: 13,
                          color: c.brand,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      size: 17,
                      color: c.brand,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(
            width: 1,
            margin: const EdgeInsets.symmetric(vertical: 10),
            color: c.divider,
          ),
          Expanded(
            child: InkWell(
              onTap: () => _openDetail(task),
              child: Container(
                constraints: const BoxConstraints(
                  minHeight: NmTokens.touchTarget,
                ),
                padding: const EdgeInsets.symmetric(horizontal: NmSpace.sm),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.forum_outlined,
                      size: 15,
                      color: c.inkSecondary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '查看原文',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NmTextStyles.bodyStrong.copyWith(
                          fontSize: 13,
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 17,
                      color: c.inkPlaceholder,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 无分析依据时，卡片底部仅保留单行「查看原文」。
  Widget _contextOnlyFooter(ExtractedItem task) {
    final c = context.nmColors;
    return InkWell(
      onTap: () => _openDetail(task),
      child: Container(
        constraints: const BoxConstraints(minHeight: NmTokens.touchTarget),
        padding: const EdgeInsets.symmetric(horizontal: NmSpace.md),
        child: Row(
          children: [
            Icon(Icons.forum_outlined, size: 15, color: c.inkSecondary),
            const SizedBox(width: 6),
            Text(
              '查看原文',
              style: NmTextStyles.bodyStrong.copyWith(
                fontSize: 13,
                color: c.inkSecondary,
              ),
            ),
            const Spacer(),
            Icon(
              Icons.chevron_right_rounded,
              size: 17,
              color: c.inkPlaceholder,
            ),
          ],
        ),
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
