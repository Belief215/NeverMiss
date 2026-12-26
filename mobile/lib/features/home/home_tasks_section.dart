part of 'home_page.dart';

extension _HomeTasksSection on _HomePageState {
  // ---------------------------------------------------------------------------
  // 4) 今日关键任务（统一 NmSectionHeader + 内嵌 3px 语义竖条白卡 + 保留左滑操作）
  // ---------------------------------------------------------------------------
  Widget _taskSection() {
    return Padding(
      padding: const EdgeInsets.only(bottom: NmSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NmSectionHeader(
            title: '今日关键任务',
            icon: Icons.task_alt_rounded,
            accent: _urgentCount > 0
                ? context.nmColors.danger
                : context.nmColors.brand,
            trailing: NmBadge(
              label: '${_tasks.length} 项待办',
              tone: _urgentCount > 0
                  ? NmBadgeTone.danger
                  : NmBadgeTone.neutral,
            ),
          ),
          if (_tasksLoading)
            const NmStateView.loading(title: '正在加载今日关键任务…')
          else if (_tasksError.isNotEmpty)
            NmStateView.error(title: _tasksError, onRetry: _loadTasks)
          else if (_tasks.isEmpty)
            const NmStateView.empty(
              icon: Icons.check_circle_outline,
              title: '今日暂无待处理任务',
              description: '群聊中出现任务、日程或文件时会自动汇总到这里。',
            )
          else
            Column(
              children: [
                for (var i = 0; i < _tasks.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i == _tasks.length - 1 ? 0 : NmSpace.cardGap,
                    ),
                    child: NmSwipeAction(
                      actionLabel: '标记已处理',
                      actionIcon: Icons.check_rounded,
                      actionColor: context.nmColors.success,
                      threshold: -84,
                      withResistance: false,
                      strictEquality: true,
                      groupController: _swipeGroup,
                      itemKey: _tasks[i].id ?? i,
                      onAction: () => _completeTask(_tasks[i]),
                      child: _taskCard(_tasks[i]),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// 克制白卡 + 内嵌 3px 语义竖条（红=紧急/过期，琥珀=有截止，钴蓝=常规）。
  Widget _taskCard(ExtractedItem task) {
    final c = context.nmColors;
    final expired = task.expired;
    final (barColor, badgeTone) = expired || task.urgent
        ? (c.danger, NmBadgeTone.danger)
        : task.dueTime != null
            ? (c.warning, NmBadgeTone.warning)
            : (c.brand, NmBadgeTone.brand);

    final platform = platformVisualOf(task.platformType);
    final (platformBg, platformFg) = switch (platform.text) {
      'blue' => (c.brandSoft, c.brand),
      'green' => (c.successSoft, c.success),
      _ => (c.surfaceSubtle, c.inkSecondary),
    };
    final owners = task.owners.take(3).toList();

    return NmPressable(
      soft: true,
      onTap: () => _openTaskDetail(task),
      child: NmCard(
        radius: NmTokens.radiusMd,
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 3,
              height: 40,
              decoration: BoxDecoration(
                color: barColor,
                borderRadius: BorderRadius.circular(NmTokens.radiusPill),
              ),
            ),
            const SizedBox(width: NmSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          task.title.isEmpty ? '未命名任务' : task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: NmTextStyles.cardTitle.copyWith(
                            color: c.inkPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: NmSpace.xs),
                      Container(
                        width: 20,
                        height: 20,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: platformBg,
                          borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                        ),
                        child: Text(
                          platform.label,
                          style: NmTextStyles.micro.copyWith(
                            fontSize: 10,
                            letterSpacing: 0,
                            color: platformFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: NmSpace.xs),
                  Row(
                    children: [
                      NmBadge(
                        label: _taskTimeText(task),
                        tone: badgeTone,
                        icon: Icons.schedule,
                        compact: true,
                      ),
                      if (task.groupName.isNotEmpty) ...[
                        const SizedBox(width: NmSpace.xs),
                        Expanded(
                          child: Text(
                            '· ${task.groupName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NmTextStyles.caption.copyWith(
                              color: c.inkMuted,
                            ),
                          ),
                        ),
                      ] else
                        const Spacer(),
                      if ((task.fileCount ?? 0) > 0) ...[
                        const SizedBox(width: NmSpace.xs),
                        Icon(
                          Icons.attach_file,
                          size: 13,
                          color: c.inkMuted,
                        ),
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
            if (owners.isNotEmpty) ...[
              const SizedBox(width: NmSpace.sm),
              _ownerAvatars(owners),
            ],
          ],
        ),
      ),
    );
  }

  Widget _ownerAvatars(List<String> owners) {
    final c = context.nmColors;
    final palette = [
      c.brand,
      NmTokens.indigo600,
      c.inkSecondary,
      c.success,
    ];
    return SizedBox(
      width: 26.0 + (owners.length - 1) * 16.0,
      height: 26,
      child: Stack(
        children: [
          for (var i = 0; i < owners.length; i++)
            Positioned(
              left: i * 16.0,
              child: Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette[i % palette.length],
                  shape: BoxShape.circle,
                  border: Border.all(color: c.surfaceCard, width: 1.5),
                ),
                child: Text(
                  owners[i].isEmpty ? '未' : owners[i].substring(0, 1),
                  style: NmTextStyles.micro.copyWith(
                    fontSize: 11,
                    letterSpacing: 0,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 时间展示文案（与既有业务规则 100% 一致）。
  String _taskTimeText(ExtractedItem task) {
    if (task.expired) return '已过期';
    final due = task.dueTime;
    if (due == null) {
      return task.statusDesc.isNotEmpty ? task.statusDesc : '待处理';
    }
    final now = DateTime.now();
    final sameDay =
        due.year == now.year && due.month == now.month && due.day == now.day;
    final hh = due.hour.toString().padLeft(2, '0');
    final mm = due.minute.toString().padLeft(2, '0');
    if (sameDay) {
      final hours = due.difference(now).inHours;
      if (hours > 0 && hours <= 8) return '仅剩 $hours 小时';
      return '今天 $hh:$mm';
    }
    final mo = due.month.toString().padLeft(2, '0');
    final d = due.day.toString().padLeft(2, '0');
    return '$mo-$d $hh:$mm';
  }
}
