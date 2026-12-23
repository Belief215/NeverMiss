part of 'home_page.dart';

extension _HomeTasksSection on _HomePageState {
  // ---------------------------------------------------------------------------
  // 4) 今日关键任务。H5 `.section-header` + `.task-list-v2` + `.v2-task-item`
  // ---------------------------------------------------------------------------
  Widget _taskSection() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline, size: 20, color: NmTokens.red500),
              const SizedBox(width: 8),
              const Text(
                '今日关键任务',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: NmTokens.textPrimary,
                ),
              ),
              const Spacer(),
              // H5 `.badge.badge-red-light`：红底浅色 + 红字。
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: NmTokens.red100,
                  borderRadius: BorderRadius.circular(NmTokens.radiusXs),
                ),
                child: Text(
                  '${_tasks.length} 项待办',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: NmTokens.red700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_tasksLoading)
            const NmStateView.loading(title: '正在加载今日关键任务…')
          else if (_tasksError.isNotEmpty)
            NmStateView.error(title: _tasksError, onRetry: _loadTasks)
          else if (_tasks.isEmpty)
            // 保留带图标的空态（比 H5 的纯文字信息更完整），并居中。
            const NmStateView.empty(
              icon: Icons.check_circle_outline,
              title: '今日暂无待处理任务',
              description: '群聊中出现任务、日程或文件时会自动汇总到这里。',
            )
          else
            // H5: gap 12px，每项错峰 80ms。
            Column(
              children: [
                for (var i = 0; i < _tasks.length; i++)
                  Padding(
                    padding: EdgeInsets.only(bottom: i == _tasks.length - 1 ? 0 : 12),
                    // H5 首页的滑动参数：阈值 -80、无阻尼、严格相等判定。
                    child: NmSwipeAction(
                      actionLabel: '标记已处理',
                      threshold: -80,
                      withResistance: false,
                      strictEquality: true,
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

  /// H5 `.v2-task-item`：白底、md 圆角、左侧 4px 语义边框、14/16 内距。
  Widget _taskCard(ExtractedItem task) {
    final expired = task.expired;
    // H5 `getTaskTimeVisual` 的边框语义：过期/紧急→红，有截止→橙，其余→蓝。
    final borderColor = expired || task.urgent
        ? NmTokens.red500
        : task.dueTime != null
            ? NmTokens.orange500
            : NmTokens.blue600;
    final platform = platformVisualOf(task.platformType);
    final accent = expired || task.urgent
        ? NmTokens.red600
        : task.dueTime != null
            ? NmTokens.orange600
            : NmTokens.blue600;
    final accentBg = expired || task.urgent
        ? NmTokens.red50
        : task.dueTime != null
            ? NmTokens.orange50
            : NmTokens.blue50;
    final platformBg = switch (platform.text) {
      'blue' => NmTokens.blue100,
      'green' => NmTokens.green100,
      _ => NmTokens.purple100,
    };
    final platformFg = switch (platform.text) {
      'blue' => NmTokens.blue600,
      'green' => NmTokens.green600,
      _ => NmTokens.purple600,
    };
    final owners = task.owners.take(3).toList();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: NmTokens.bgCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        boxShadow: NmTokens.shadowCard,
        border: Border(left: BorderSide(color: borderColor, width: 4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        task.title.isEmpty ? '未命名任务' : task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: NmTokens.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // H5 `.v2-platform-icon`：18×18 单字平台角标。
                    Container(
                      width: 18,
                      height: 18,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: platformBg,
                        borderRadius: BorderRadius.circular(NmTokens.radiusXs),
                      ),
                      child: Text(
                        platform.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: platformFg,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    // H5 `.v2-time-badge`：时间语义胶囊。
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: accentBg,
                        borderRadius: BorderRadius.circular(NmTokens.radiusXs),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.access_time, size: 12, color: accent),
                          const SizedBox(width: 4),
                          Text(
                            _taskTimeText(task),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (task.groupName.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      // H5 `.v2-group-name::before` 的「•」分隔符。
                      Text(
                        '• ${task.groupName}',
                        style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                      ),
                    ],
                    const Spacer(),
                    if ((task.fileCount ?? 0) > 0) ...[
                      const Icon(Icons.attach_file, size: 12, color: NmTokens.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        '${task.fileCount}',
                        style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          // H5 `.v2-avatar-group`：负责人首字头像，最多 3 个，重叠 -10px。
          if (owners.isNotEmpty) ...[
            const SizedBox(width: 12),
            SizedBox(
              width: 28.0 + (owners.length - 1) * 18.0,
              height: 28,
              child: Stack(
                children: [
                  for (var i = 0; i < owners.length; i++)
                    Positioned(
                      left: i * 18.0,
                      child: Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: [
                            NmTokens.blue500,
                            NmTokens.purple500,
                            NmTokens.orange500,
                            NmTokens.green500,
                          ][i % 4],
                          shape: BoxShape.circle,
                          border: Border.all(color: NmTokens.bgCard, width: 2),
                        ),
                        child: Text(
                          owners[i].isEmpty ? '未' : owners[i].substring(0, 1),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: NmTokens.textInverse,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// H5 `getTaskTimeVisual` 的时间文案。
  ///
  /// 已过期 → 「已过期」；有截止时间：今天且 ≤8 小时 → 「仅剩 N 小时」，
  /// 今天 → 「今天 HH:mm」，其他 → 「MM-DD HH:mm」；无截止 → 状态描述。
  String _taskTimeText(ExtractedItem task) {
    if (task.expired) return '已过期';
    final due = task.dueTime;
    if (due == null) {
      return task.statusDesc.isNotEmpty ? task.statusDesc : '待处理';
    }
    final now = DateTime.now();
    final sameDay = due.year == now.year && due.month == now.month && due.day == now.day;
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
