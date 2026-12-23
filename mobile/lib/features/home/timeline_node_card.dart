part of 'timeline_sheet.dart';

extension _TimelineNodeCards on _TimelineSheetState {
  /// H5 `.timeline-node`：时间块（52px 右对齐）+ 圆点 + 卡片。
  Widget _node(ExtractedItem task) {
    final tone = task.done
        ? _NodeTone.done
        : task.expired
            ? _NodeTone.expired
            : _NodeTone.active;
    final level = priorityLevelOf(task.priority);
    final time = task.dueTime;

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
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
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1,
                    color: tone == _NodeTone.expired
                        ? NmTokens.gray400
                        : NmTokens.gray900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  switch (tone) {
                    _NodeTone.done => 'Done',
                    _NodeTone.expired => 'Expired',
                    _NodeTone.active => 'Planned',
                  },
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: tone == _NodeTone.expired
                        ? NmTokens.borderLight
                        : NmTokens.gray500,
                  ),
                ),
              ],
            ),
          ),
          // 节点圆点：12px，3px 与抽屉底同色描边，按优先级着色。
          Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.only(left: 15, right: 14, top: 2),
            decoration: BoxDecoration(
              color: switch (tone) {
                _NodeTone.expired => NmTokens.borderLight,
                _NodeTone.done => NmTokens.green500,
                _NodeTone.active => switch (level) {
                    NmPriorityLevel.high => NmTokens.red500,
                    NmPriorityLevel.medium => NmTokens.orange500,
                    NmPriorityLevel.low || NmPriorityLevel.muted => NmTokens.green500,
                  },
              },
              shape: BoxShape.circle,
              border: Border.all(color: NmTokens.bgSoft, width: 3),
            ),
          ),
          Expanded(child: _card(task, tone, level)),
        ],
      ),
    );
  }

  Widget _card(ExtractedItem task, _NodeTone tone, NmPriorityLevel level) {
    final muted = tone == _NodeTone.expired;

    return Container(
      decoration: BoxDecoration(
        color: muted ? NmTokens.bgSoft : NmTokens.bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x08000000)),
        boxShadow: muted
            ? null
            : const [
                BoxShadow(color: Color(0x0A000000), offset: Offset(0, 4), blurRadius: 12),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: [
            // 左侧 4px 优先级色条。
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(
                width: 4,
                color: muted
                    ? NmTokens.borderLight
                    : switch (level) {
                        NmPriorityLevel.high => NmTokens.red500,
                        NmPriorityLevel.medium => NmTokens.orange400,
                        NmPriorityLevel.low || NmPriorityLevel.muted => NmTokens.green500,
                      },
              ),
            ),
            Opacity(
              opacity: muted ? 0.78 : 1,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            task.title.isEmpty ? '未命名行程' : task.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                              color: muted ? NmTokens.gray500 : NmTokens.gray900,
                            ),
                          ),
                        ),
                        if (task.statusDesc.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          _statusPill(task.statusDesc, tone),
                        ],
                      ],
                    ),
                    if (task.content.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        task.content,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: muted ? NmTokens.gray400 : NmTokens.gray500,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.send_outlined, size: 12, color: NmTokens.emerald500),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            task.groupName.isEmpty ? '未知群聊' : task.groupName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: muted ? NmTokens.gray400 : NmTokens.gray500,
                            ),
                          ),
                        ),
                        if ((task.fileCount ?? 0) > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: muted ? NmTokens.bgSoft : NmTokens.gray100,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.attach_file, size: 12, color: NmTokens.gray400),
                                const SizedBox(width: 4),
                                Text(
                                  '${task.fileCount}',
                                  style: const TextStyle(fontSize: 11, color: NmTokens.gray500),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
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

  /// H5 `.status-pill`：active 蓝 / done 绿 / expired 灰。
  Widget _statusPill(String text, _NodeTone tone) {
    final (bg, fg) = switch (tone) {
      _NodeTone.active => (NmTokens.blue50, NmTokens.blue600),
      _NodeTone.done => (NmTokens.green50, NmTokens.green600),
      _NodeTone.expired => (NmTokens.bgSoft, NmTokens.gray500),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(NmTokens.radiusPill),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}
