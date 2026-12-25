part of 'timeline_sheet.dart';

extension _TimelineNodeCards on _TimelineSheetState {
  /// 时间线节点：左侧时间块（52px 右对齐）+ 语义圆点 + 克制白卡。
  Widget _node(ExtractedItem task) {
    final c = context.nmColors;
    final tone = task.done
        ? _NodeTone.done
        : task.expired
            ? _NodeTone.expired
            : _NodeTone.active;
    final level = priorityLevelOf(task.priority);
    final time = task.dueTime;

    final dotColor = switch (tone) {
      _NodeTone.expired => c.inkPlaceholder,
      _NodeTone.done => c.success,
      _NodeTone.active => switch (level) {
          NmPriorityLevel.high => c.danger,
          NmPriorityLevel.medium => c.warning,
          NmPriorityLevel.low || NmPriorityLevel.muted => c.brand,
        },
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: NmSpace.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const SizedBox(height: 2),
                Text(
                  time == null
                      ? '--:--'
                      : '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                  style: NmTextStyles.bodyStrong.copyWith(
                    height: 1.1,
                    color: tone == _NodeTone.expired
                        ? c.inkPlaceholder
                        : c.inkPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  switch (tone) {
                    _NodeTone.done => '已完成',
                    _NodeTone.expired => '已过期',
                    _NodeTone.active => '待进行',
                  },
                  style: NmTextStyles.micro.copyWith(
                    fontSize: 10,
                    letterSpacing: 0,
                    color: tone == _NodeTone.expired
                        ? c.inkPlaceholder
                        : c.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.only(left: 3, right: 12, top: 3),
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              border: Border.all(color: c.surfaceCanvas, width: 2.5),
            ),
          ),
          Expanded(child: _card(task, tone, level, dotColor)),
        ],
      ),
    );
  }

  Widget _card(
    ExtractedItem task,
    _NodeTone tone,
    NmPriorityLevel level,
    Color barColor,
  ) {
    final c = context.nmColors;
    final muted = tone == _NodeTone.expired;

    return Opacity(
      opacity: muted ? 0.75 : 1,
      child: NmCard(
        radius: NmTokens.radiusMd,
        elevated: !muted,
        backgroundColor: muted ? c.surfaceSubtle : c.surfaceCard,
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 3,
              height: 36,
              margin: const EdgeInsets.only(top: 2),
              decoration: BoxDecoration(
                color: muted ? c.borderStrong : barColor,
                borderRadius: BorderRadius.circular(NmTokens.radiusPill),
              ),
            ),
            const SizedBox(width: NmSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          task.title.isEmpty ? '未命名行程' : task.title,
                          style: NmTextStyles.cardTitle.copyWith(
                            color: muted ? c.inkMuted : c.inkPrimary,
                          ),
                        ),
                      ),
                      if (task.statusDesc.isNotEmpty) ...[
                        const SizedBox(width: NmSpace.xs),
                        NmBadge(
                          label: task.statusDesc,
                          compact: true,
                          tone: switch (tone) {
                            _NodeTone.active => NmBadgeTone.brand,
                            _NodeTone.done => NmBadgeTone.success,
                            _NodeTone.expired => NmBadgeTone.neutral,
                          },
                        ),
                      ],
                    ],
                  ),
                  if (task.content.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      task.content,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: NmTextStyles.caption.copyWith(
                        height: 1.5,
                        color: muted ? c.inkPlaceholder : c.inkSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: NmSpace.xs),
                  Row(
                    children: [
                      Icon(
                        Icons.groups_outlined,
                        size: 13,
                        color: c.inkMuted,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          task.groupName.isEmpty ? '未知群聊' : task.groupName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: NmTextStyles.caption.copyWith(
                            color: muted ? c.inkPlaceholder : c.inkMuted,
                          ),
                        ),
                      ),
                      if ((task.fileCount ?? 0) > 0) ...[
                        const SizedBox(width: NmSpace.xs),
                        Icon(Icons.attach_file, size: 12, color: c.inkMuted),
                        const SizedBox(width: 2),
                        Text(
                          '${task.fileCount}',
                          style: NmTextStyles.caption.copyWith(
                            color: c.inkMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
