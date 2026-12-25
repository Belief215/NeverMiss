part of 'history_page.dart';

extension _HistorySearchHeader on _HistoryPageState {
  /// 统一页头（复用 `NmPageHeader`）。
  Widget _header() {
    return const NmPageHeader(
      title: '历史记录',
      subtitle: '找回过去的任务、文件与上下文',
    );
  }

  /// Memory Index 概览卡（委托至 [HistoryMemoryCard]）。
  Widget _memoryIndex() {
    return HistoryMemoryCard(
      stats: _stats,
      unavailable: _loading || _statsLoading,
      hasFilter: _hasFilter,
    );
  }

  /// 筛选面板：统一白卡容器包裹模式分段、搜索框、类型与时间范围筛选。
  Widget _searchPanel() {
    final c = context.nmColors;
    return NmCard(
      padding: const EdgeInsets.all(NmSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: c.surfaceSubtle,
              borderRadius: BorderRadius.circular(NmTokens.radiusMd),
            ),
            child: Row(
              children: [
                Expanded(child: _modeTab('find', '找内容', Icons.search_rounded)),
                Expanded(
                  child: _modeTab('review', '看回顾', Icons.history_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: NmSpace.sm),
          _searchInput(c),
          const SizedBox(height: NmSpace.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in const [
                ('', '全部'),
                ('TASK', '任务'),
                ('FILE', '文件'),
                ('SCHEDULE', '日程'),
              ])
                _typePill(
                  label: entry.$2,
                  selected: _type == entry.$1,
                  onTap: () => _selectType(entry.$1),
                ),
            ],
          ),
          const SizedBox(height: NmSpace.xs),
          Divider(height: 1, color: c.divider),
          const SizedBox(height: 6),
          _timeRangeRow(c),
          if (_selectedDay.isNotEmpty) _selectedDayRow(),
        ],
      ),
    );
  }

  Widget _searchInput(NmColors c) {
    return Container(
      constraints: const BoxConstraints(minHeight: NmTokens.touchTarget),
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: c.surfaceSubtle,
        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        border: Border.all(color: c.borderHairline),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 18, color: c.inkPlaceholder),
          const SizedBox(width: NmSpace.xs),
          Expanded(
            child: TextField(
              controller: _keywordController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(),
              style: NmTextStyles.body.copyWith(color: c.inkPrimary),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: '搜索标题、文件名或群聊',
                hintStyle: NmTextStyles.body.copyWith(color: c.inkPlaceholder),
              ),
            ),
          ),
          if (_keywordController.text.isNotEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(NmTokens.radiusPill),
              onTap: () {
                _keywordController.clear();
                _load();
              },
              child: SizedBox(
                width: NmTokens.touchTarget,
                height: NmTokens.touchTarget,
                child: Icon(Icons.close_rounded, size: 16, color: c.inkMuted),
              ),
            ),
        ],
      ),
    );
  }

  Widget _timeRangeRow(NmColors c) {
    return Row(
      children: [
        Icon(Icons.calendar_today_outlined, size: 13, color: c.inkPlaceholder),
        const SizedBox(width: 5),
        Text('时间', style: NmTextStyles.caption.copyWith(color: c.inkMuted)),
        const SizedBox(width: NmSpace.xs),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 6,
            runSpacing: 2,
            children: [
              for (final entry in const [
                ('', '全部时间'),
                ('7', '近 7 天'),
                ('30', '近 30 天'),
              ])
                _rangeOption(
                  label: entry.$2,
                  selected: _selectedDay.isEmpty && _range == entry.$1,
                  onTap: () => _selectRange(entry.$1),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _selectedDayRow() {
    return Padding(
      padding: const EdgeInsets.only(top: NmSpace.xxs),
      child: Row(
        children: [
          NmBadge(
            label: '仅看 $_selectedDay',
            tone: NmBadgeTone.brand,
            compact: true,
          ),
          const Spacer(),
          TextButton(
            onPressed: () {
              _update(() => _selectedDay = '');
              _load();
            },
            style: TextButton.styleFrom(
              minimumSize: const Size(0, NmTokens.touchTarget),
            ),
            child: const Text('清除日期', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _modeTab(String mode, String label, IconData icon) {
    final c = context.nmColors;
    final active = _mode == mode;
    return GestureDetector(
      onTap: () => _switchMode(mode),
      child: AnimatedContainer(
        duration: NmTokens.motionFast,
        curve: NmTokens.easeStandard,
        constraints: const BoxConstraints(minHeight: 38),
        decoration: BoxDecoration(
          color: active ? c.surfaceCard : Colors.transparent,
          borderRadius: BorderRadius.circular(NmTokens.radiusSm + 2),
          boxShadow: active ? NmTokens.shadowSubtle : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: active ? c.brand : c.inkMuted),
            const SizedBox(width: 6),
            Text(
              label,
              style: NmTextStyles.label.copyWith(
                fontSize: 13,
                color: active ? c.brand : c.inkMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _typePill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final c = context.nmColors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: NmTokens.motionFast,
        curve: NmTokens.easeStandard,
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? c.brandSoft : c.surfaceSubtle,
          borderRadius: BorderRadius.circular(NmTokens.radiusPill),
          border: Border.all(
            color: selected ? c.brandBorder : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: NmTextStyles.label.copyWith(
            color: selected ? c.brand : c.inkSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _rangeOption({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final c = context.nmColors;
    return InkWell(
      borderRadius: BorderRadius.circular(NmTokens.radiusSm),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 34),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: NmTextStyles.caption.copyWith(
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? c.brand : c.inkMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 结果标题：标题 + 来源群聊计数 + 重置或排序提示。
  Widget _resultsHeading() {
    final c = context.nmColors;
    final title = _mode == 'review'
        ? '时光回顾'
        : _hasFilter
            ? '查找结果'
            : '全部记录';
    final caption = _loading
        ? '正在整理记录…'
        : _error.isNotEmpty
            ? '记录暂时无法加载'
            : (_stats?.groupCount ?? 0) > 0
                ? '${_stats!.groupCount} 个来源群聊'
                : '';

    return Padding(
      padding: const EdgeInsets.only(top: NmSpace.xl, bottom: NmSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: NmTextStyles.sectionTitle.copyWith(color: c.inkPrimary),
                ),
                if (caption.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    caption,
                    style: NmTextStyles.caption.copyWith(color: c.inkMuted),
                  ),
                ],
              ],
            ),
          ),
          if (_hasFilter)
            TextButton(
              onPressed: _resetFilters,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, NmTokens.touchTarget),
              ),
              child: const Text('重置', style: TextStyle(fontSize: 12)),
            )
          else
            Text(
              '按记录时间',
              style: NmTextStyles.caption.copyWith(color: c.inkPlaceholder),
            ),
        ],
      ),
    );
  }
}
