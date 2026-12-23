part of 'home_page.dart';

extension _HomeCalendarFiles on _HomePageState {
  // ---------------------------------------------------------------------------
  // 5) 工作日程表。H5 `.cal-header` + `.sleek-calendar-card` + `.cal-cell`
  // ---------------------------------------------------------------------------
  Widget _calendarSection() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                const Icon(Icons.calendar_today_outlined,
                    size: 20, color: NmTokens.blue500),
                const SizedBox(width: 8),
                const Text(
                  '工作日程表',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: NmTokens.textPrimary,
                  ),
                ),
                const Spacer(),
                // H5 `.cal-nav`：细边框控制组，含两个 36×36 按钮与月份标签。
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: NmTokens.borderLight),
                    borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                    color: NmTokens.bgCard,
                  ),
                  child: Row(
                    children: [
                      _navButton(Icons.chevron_left, _prevMonth),
                      SizedBox(
                        width: 76,
                        child: Text(
                          '${_month.year}年 ${_month.month}月',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: NmTokens.textPrimary,
                          ),
                        ),
                      ),
                      _navButton(Icons.chevron_right, _nextMonth),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // H5 `.sleek-calendar-card`：透明底、上下细线、无圆角无阴影。
          Container(
            padding: const EdgeInsets.only(bottom: 8),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: NmTokens.divider),
                bottom: BorderSide(color: NmTokens.divider),
              ),
            ),
            child: Column(
              children: [
                // 星期表头
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      for (final d in ['日', '一', '二', '三', '四', '五', '六'])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              d,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: NmTokens.textMuted,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                _monthGrid(),
              ],
            ),
          ),
          if (_scheduleLoading)
            const NmStateView.loading(title: '正在加载工作日程…')
          else if (_scheduleError.isNotEmpty)
            NmStateView.error(title: _scheduleError, onRetry: _loadSchedule),
        ],
      ),
    );
  }

  Widget _navButton(IconData icon, VoidCallback onTap) {
    return NmPressable(
      onTap: onTap,
      child: SizedBox(
        width: 36,
        height: 36,
        child: Icon(icon, size: 18, color: NmTokens.gray500),
      ),
    );
  }

  /// H5 固定 42 格（6 周 × 7 天），前置上月尾部、后置下月头部。
  Widget _monthGrid() {
    final first = DateTime(_month.year, _month.month, 1);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final prevDays = DateTime(_month.year, _month.month, 0).day;
    final leading = first.weekday % 7; // 周日为 0

    final today = DateTime.now();
    final isCurrentMonth =
        today.year == _month.year && today.month == _month.month;

    final cells = <Widget>[];
    for (var i = leading - 1; i >= 0; i--) {
      cells.add(_dayCell(prevDays - i, current: false, today: false, day: 0));
    }
    for (var d = 1; d <= daysInMonth; d++) {
      final isToday = isCurrentMonth && d == today.day;
      cells.add(_dayCell(d, current: true, today: isToday, day: d));
    }
    final remaining = 42 - cells.length;
    for (var d = 1; d <= remaining; d++) {
      cells.add(_dayCell(d, current: false, today: false, day: 0));
    }

    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 4,
      crossAxisSpacing: 4,
      children: cells,
    );
  }

  /// H5 `.cal-cell`：aspect-ratio 1、顶部对齐（文字在顶部而非居中）、
  /// 非当月 opacity 0.3、今天蓝底白字、有任务时底部彩色圆点。
  Widget _dayCell(
    int label, {
    required bool current,
    required bool today,
    required int day,
  }) {
    final hasDeadline = current && _hasDeadline(day);
    final selected = current && _selectedDay == day;

    return Opacity(
      opacity: current ? 1 : 0.3,
      child: GestureDetector(
        onTap: hasDeadline ? () => _showDay(day) : null,
        child: Container(
          decoration: BoxDecoration(
            color: today
                ? NmTokens.blue600
                : selected
                    ? NmTokens.blue50
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(NmTokens.radiusSm),
            border: selected && !today
                ? Border.all(color: NmTokens.blue600)
                : null,
          ),
          child: Column(
            children: [
              const SizedBox(height: 6),
              Text(
                '$label',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: today ? FontWeight.w600 : FontWeight.w500,
                  color: today ? NmTokens.textInverse : NmTokens.textPrimary,
                ),
              ),
              const Spacer(),
              if (hasDeadline)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: _priorityDotColor(_dayPriority(day)),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 6) 今日收集的文件。H5 `.file-scroll-gallery` 横向画廊 + 150px 卡片
  // ---------------------------------------------------------------------------
  Widget _fileSection() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '今日收集的文件',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: NmTokens.textPrimary,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: NmTokens.bgSoft,
                  borderRadius: BorderRadius.circular(NmTokens.radiusXs),
                ),
                child: Text(
                  '${_files.length} 个文件',
                  style: const TextStyle(fontSize: 12, color: NmTokens.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_filesLoading)
            const NmStateView.loading(title: '正在加载今日文件…')
          else if (_filesError.isNotEmpty)
            NmStateView.error(title: _filesError, onRetry: _loadFiles)
          else if (_files.isEmpty)
            const NmStateView.empty(
              icon: Icons.folder_open_outlined,
              title: '今日暂无同步完成的文件',
              description: '群聊中的附件同步完成后会出现在这里。',
            )
          else
            // H5 `scroll-view scroll-x` + `white-space: nowrap`
            SizedBox(
              height: 148,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _files.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) => _fileCard(_files[i], i),
              ),
            ),
        ],
      ),
    );
  }

  /// H5 `.file-item`：宽 150、四色渐变底轮换、左上来源标签、右上云转存、
  /// 图标方块、文件名、大小·相对时间。
  Widget _fileCard(FileInfo file, int index) {
    // H5 `getFileVisualStyle`：按 index 轮换红蓝紫绿。
    const pool = [
      (bg: NmTokens.red50, border: NmTokens.red100, dot: NmTokens.red500, icon: NmTokens.red600),
      (bg: NmTokens.blue50, border: NmTokens.blue100, dot: NmTokens.blue500, icon: NmTokens.blue600),
      (bg: NmTokens.purple50, border: NmTokens.purple100, dot: NmTokens.purple500, icon: NmTokens.purple600),
      (bg: NmTokens.green50, border: NmTokens.green100, dot: NmTokens.green500, icon: NmTokens.green600),
    ];
    final style = pool[index % pool.length];

    return NmPressable(
      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${file.name} 已收录，AI 正在学习')),
      ),
      child: Container(
        width: 150,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [style.bg, NmTokens.bgCard],
          ),
          borderRadius: BorderRadius.circular(NmTokens.radiusMd),
          border: Border.all(color: style.border),
        ),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 来源标签：圆点 + 群名 + 底部分隔线
                Container(
                  padding: const EdgeInsets.only(bottom: 8),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: NmTokens.borderSoft)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: style.dot, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          file.groupName.isEmpty ? '未命名群组' : file.groupName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: NmTokens.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: style.bg,
                    borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                  ),
                  child: Icon(Icons.insert_drive_file_outlined, size: 16, color: style.icon),
                ),
                const SizedBox(height: 4),
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: NmTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${file.size} · ${relativeUploadTime(file.uploadTime)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                ),
              ],
            ),
            // H5 `.cloud-save-btn`：右上角圆形转存按钮。
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: const Color(0xE6FFFFFF),
                  shape: BoxShape.circle,
                  boxShadow: NmTokens.shadowCard,
                ),
                child: const Icon(Icons.cloud_download_outlined,
                    size: 14, color: NmTokens.gray600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _priorityDotColor(NmPriorityLevel level) => switch (level) {
      NmPriorityLevel.high => NmTokens.red500,
      NmPriorityLevel.medium => NmTokens.orange500,
      NmPriorityLevel.low => NmTokens.green500,
      NmPriorityLevel.muted => NmTokens.gray300,
    };
