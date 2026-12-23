part of 'insights_page.dart';

extension _InsightsCardSection on _InsightsPageState {
  /// H5 `.insight-card`：白底、lg 圆角、卡片阴影、底部操作条。
  Widget _insightCard(ExtractedItem task) {
    final hasReasoning = task.aiReasoning.trim().isNotEmpty;
    final expanded = _isExpanded(task);
    final busy = _archiving.contains('${task.id}');
    final tags = _parseTags(task.tag);

    return Container(
      decoration: BoxDecoration(
        color: NmTokens.bgCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        boxShadow: NmTokens.shadowCard,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // H5 `.icon-square`：40×40，按重要度着渐变，白色图标。
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: _importanceGradient(task.importancePercentage ?? 0),
                    ),
                    borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                    boxShadow: NmTokens.shadowCard,
                  ),
                  child: Icon(_taskTypeIcon(task.itemType), size: 16, color: NmTokens.textInverse),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (tags.isNotEmpty) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final t in tags)
                              Container(
                                height: 24,
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: NmTokens.bgSoft,
                                  border: Border.all(color: NmTokens.borderLight),
                                  borderRadius: BorderRadius.circular(NmTokens.radiusXs),
                                ),
                                child: Text(
                                  t,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: NmTokens.textSecondary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                      Text(
                        task.title.isEmpty ? '未命名洞察' : task.title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                          color: NmTokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // 元信息行：时间 / 消息数 / 附件数。
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          _metaItem(
                            Icons.access_time,
                            _formatTime(task.taskCreationTime ?? task.createdAt),
                          ),
                          _metaItem(Icons.chat_bubble_outline, '${task.msgCount ?? 0} 条消息'),
                          if ((task.fileCount ?? 0) > 0)
                            _metaItem(Icons.attach_file, '${task.fileCount} 个文件'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // 群聊行：平台标识 + 群名。
                      Row(
                        children: [
                          _platformBadge(task.platformType),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              task.groupName.isEmpty ? '未知群聊' : task.groupName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, color: NmTokens.textSecondary),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // 重要度：标签 + 进度条 + 百分比。
                      Row(
                        children: [
                          const Text(
                            'AI 重要度:',
                            style: TextStyle(fontSize: 12, color: NmTokens.textMuted),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 120),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                                child: Container(
                                  height: 8,
                                  color: NmTokens.bgSoft,
                                  child: FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor:
                                        ((task.importancePercentage ?? 0) / 100).clamp(0.0, 1.0),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: _importanceGradient(
                                            task.importancePercentage ?? 0,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${task.importancePercentage ?? 0}%',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: NmTokens.textSecondary,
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
          // 分析依据折叠
          if (hasReasoning) ...[
            GestureDetector(
              onTap: () => _toggleExpanded(task),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.auto_awesome, size: 16, color: NmTokens.purple600),
                    const SizedBox(width: 6),
                    const Text(
                      '分析依据',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: NmTokens.purple600,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      size: 16,
                      color: NmTokens.purple600,
                    ),
                  ],
                ),
              ),
            ),
            if (expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [NmTokens.purple50, NmTokens.bgCard],
                    ),
                    border: Border.all(color: NmTokens.borderSoft),
                    borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.auto_awesome, size: 16, color: NmTokens.purple600),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '推荐理由:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: NmTokens.purple700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              task.aiReasoning.isEmpty ? '暂无分析说明' : task.aiReasoning,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.5,
                                color: NmTokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
          // 底部操作条：原文 / 标记处理。
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: NmTokens.bgSoft,
              border: Border(top: BorderSide(color: NmTokens.borderSoft)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openDetail(task),
                    icon: const Icon(Icons.chat_bubble_outline,
                        size: 15, color: NmTokens.textSecondary),
                    label: const Text(
                      '原文',
                      style: TextStyle(fontSize: 12, color: NmTokens.textSecondary),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: NmTokens.bgCard,
                      side: const BorderSide(color: NmTokens.borderLight),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                      ),
                      minimumSize: const Size.fromHeight(NmTokens.touchTarget),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: busy ? null : () => _archive(task),
                    icon: const Icon(Icons.check, size: 15, color: NmTokens.textInverse),
                    label: Text(
                      busy ? '处理中...' : '标记处理',
                      style: const TextStyle(fontSize: 12, color: NmTokens.textInverse),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: NmTokens.purple600,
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: NmTokens.gray500),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12, color: NmTokens.textMuted)),
      ],
    );
  }
}
