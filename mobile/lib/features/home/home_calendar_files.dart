part of 'home_page.dart';

extension _HomeCalendarFiles on _HomePageState {
  // ---------------------------------------------------------------------------
  // 5) 工作日程表（统一 NmSectionHeader + NmCard 包裹月历 + 居中圆形今日标记）
  // ---------------------------------------------------------------------------
  Widget _calendarSection() {
    final c = context.nmColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: NmSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NmSectionHeader(
            title: '工作日程表',
            icon: Icons.calendar_today_outlined,
            accent: c.brand,
            trailing: _monthSwitcher(),
          ),
          NmCard(
            padding: const EdgeInsets.fromLTRB(
              NmSpace.sm,
              NmSpace.xs,
              NmSpace.sm,
              NmSpace.sm,
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: NmSpace.xs),
                  child: Row(
                    children: [
                      for (final d in const ['日', '一', '二', '三', '四', '五', '六'])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              d,
                              textAlign: TextAlign.center,
                              style: NmTextStyles.label.copyWith(
                                color: c.inkMuted,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Divider(height: 1, color: c.divider),
                const SizedBox(height: NmSpace.xs),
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

  Widget _monthSwitcher() {
    final c = context.nmColors;
    return Container(
      decoration: BoxDecoration(
        color: c.surfaceCard,
        border: Border.all(color: c.borderHairline),
        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _navButton(Icons.chevron_left, _prevMonth),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: NmSpace.xs),
            child: Text(
              '${_month.year}年${_month.month}月',
              maxLines: 1,
              softWrap: false,
              textAlign: TextAlign.center,
              style: NmTextStyles.label.copyWith(
                color: c.inkPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          _navButton(Icons.chevron_right, _nextMonth),
        ],
      ),
    );
  }

  Widget _navButton(IconData icon, VoidCallback onTap) {
    return NmPressable(
      onTap: onTap,
      child: SizedBox(
        width: 34,
        height: 34,
        child: Icon(icon, size: 18, color: context.nmColors.inkSecondary),
      ),
    );
  }

  /// 固定 42 格（6 周 × 7 天），前置上月尾部、后置下月头部。
  Widget _monthGrid() {
    final first = DateTime(_month.year, _month.month, 1);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final prevDays = DateTime(_month.year, _month.month, 0).day;
    final leading = first.weekday % 7;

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
      childAspectRatio: 0.9,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: NmSpace.xxs,
      crossAxisSpacing: NmSpace.xxs,
      children: cells,
    );
  }

  /// 居中日历单元格：今日钴蓝圆标，选中淡蓝圆环，有截止事项时底部语义圆点。
  Widget _dayCell(
    int label, {
    required bool current,
    required bool today,
    required int day,
  }) {
    final c = context.nmColors;
    final hasDeadline = current && _hasDeadline(day);
    final selected = current && _selectedDay == day;

    return Opacity(
      opacity: current ? 1 : 0.28,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: hasDeadline ? () => _showDay(day) : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: today
                    ? c.brand
                    : selected
                        ? c.brandSoft
                        : Colors.transparent,
                shape: BoxShape.circle,
                border: selected && !today
                    ? Border.all(color: c.brandBorder)
                    : null,
              ),
              child: Text(
                '$label',
                style: NmTextStyles.caption.copyWith(
                  fontSize: 13,
                  fontWeight: today || selected
                      ? FontWeight.w600
                      : FontWeight.w500,
                  color: today
                      ? c.inkInverse
                      : selected
                          ? c.brand
                          : c.inkPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 2),
            if (hasDeadline)
              Container(
                width: 4.5,
                height: 4.5,
                decoration: BoxDecoration(
                  color: _priorityDotColor(c, _dayPriority(day)),
                  shape: BoxShape.circle,
                ),
              )
            else
              const SizedBox(height: 4.5),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 6) 今日收集的文件（去彩虹轮换：统一克制纯白文件卡 + 按文件类型柔和图标槽）
  // ---------------------------------------------------------------------------
  Widget _fileSection() {
    return Padding(
      padding: const EdgeInsets.only(bottom: NmSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NmSectionHeader(
            title: '今日收集的文件',
            icon: Icons.folder_open_outlined,
            accent: context.nmColors.brand,
            trailing: NmBadge(
              label: '${_files.length} 个文件',
              tone: NmBadgeTone.neutral,
            ),
          ),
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
            SizedBox(
              height: 152,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: NmScrollPhysics.bouncing,
                itemCount: _files.length,
                separatorBuilder: (_, _) => const SizedBox(width: NmSpace.sm),
                itemBuilder: (_, i) => _fileCard(_files[i]),
              ),
            ),
        ],
      ),
    );
  }

  /// 克制白底文件卡：按扩展名轻度区分图标语义，杜绝随机四色彩虹渐变。
  Widget _fileCard(FileInfo file) {
    final c = context.nmColors;
    final visual = _fileTypeVisual(c, file.name);

    return NmPressable(
      soft: true,
      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${file.name} 已收录，AI 正在学习')),
      ),
      child: SizedBox(
        width: 164,
        child: NmCard(
          radius: NmTokens.radiusMd,
          padding: const EdgeInsets.all(NmSpace.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: visual.bg,
                      borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                    ),
                    child: Icon(visual.icon, size: 17, color: visual.fg),
                  ),
                  const Spacer(),
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.surfaceSubtle,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.cloud_download_outlined,
                      size: 14,
                      color: c.inkMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                file.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: NmTextStyles.bodyStrong.copyWith(
                  fontSize: 13.5,
                  height: 1.35,
                  color: c.inkPrimary,
                ),
              ),
              const Spacer(),
              Text(
                file.groupName.isEmpty ? '未命名群组' : file.groupName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NmTextStyles.caption.copyWith(
                  fontSize: 11.5,
                  color: c.inkSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${file.size} · ${relativeUploadTime(file.uploadTime)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NmTextStyles.caption.copyWith(
                  fontSize: 11,
                  color: c.inkPlaceholder,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

({Color bg, Color fg, IconData icon}) _fileTypeVisual(
  NmColors c,
  String fileName,
) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.pdf')) {
    return (bg: c.dangerSoft, fg: c.danger, icon: Icons.picture_as_pdf_outlined);
  }
  if (lower.endsWith('.xls') ||
      lower.endsWith('.xlsx') ||
      lower.endsWith('.csv')) {
    return (bg: c.successSoft, fg: c.success, icon: Icons.table_chart_outlined);
  }
  if (lower.endsWith('.ppt') || lower.endsWith('.pptx')) {
    return (bg: c.warningSoft, fg: c.warning, icon: Icons.slideshow_outlined);
  }
  if (lower.endsWith('.doc') ||
      lower.endsWith('.docx') ||
      lower.endsWith('.md')) {
    return (bg: c.brandSoft, fg: c.brand, icon: Icons.description_outlined);
  }
  return (bg: c.surfaceSubtle, fg: c.inkSecondary, icon: Icons.insert_drive_file_outlined);
}

Color _priorityDotColor(NmColors c, NmPriorityLevel level) => switch (level) {
      NmPriorityLevel.high => c.danger,
      NmPriorityLevel.medium => c.warning,
      NmPriorityLevel.low => c.success,
      NmPriorityLevel.muted => c.inkPlaceholder,
    };
