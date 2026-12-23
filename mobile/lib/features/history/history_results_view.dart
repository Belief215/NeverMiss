part of 'history_page.dart';

extension _HistoryResultsView on _HistoryPageState {
  Widget _body() {
    if (_loading) return _skeleton();
    if (_error.isNotEmpty || _rows.isEmpty) return _emptyState();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_mode == 'find')
          // H5 `.history-theme .result-list { gap: 0 }`——条目之间不加间距，
          // 视觉分隔由每条自己的下分隔线承担。
          Column(
            children: [
              for (var i = 0; i < _rows.length; i++)
                HistoryRecordCard(
                  record: _rows[i],
                  onTap: () => _openDetail(_rows[i]),
                ),
            ],
          )
        else
          _reviewList(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Text(
            _truncated
                ? '已展示最近 ${_rows.length} 条，可缩小时间范围继续查找'
                : '已展示当前范围内的全部记录',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              height: 1.6,
              color: NmTokens.textPlaceholder,
            ),
          ),
        ),
      ],
    );
  }

  /// 骨架屏。对应 H5 `.skeleton-card`：图标块 + 标题条 + 两行内容条。
  Widget _skeleton() {
    return Column(
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == 2 ? 0 : 12),
            child: NmPulseBreath(
              child: HistorySkeletonCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: NmTokens.gray100,
                        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          HistorySkeletonBar(height: 16, widthFactor: 0.75),
                          HistorySkeletonBar(height: 12, widthFactor: 1, marginTop: 14),
                          HistorySkeletonBar(height: 10, widthFactor: 0.5, marginTop: 14),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// 空态 / 错误态。
  ///
  /// 保留 Flutter 的图标版设计（比 H5 的纯文字信息更完整），并沿用 H5 的文案。
  /// 结构与首页 / 洞察 / 群聊一致：**直接使用 [NmStateView]，不额外包卡片**。
  Widget _emptyState() {
    final isError = _error.isNotEmpty;
    final title = isError
        ? '记录暂时没有加载出来'
        : _hasFilter
            ? '没有找到匹配内容'
            : '你的工作记忆，从这里开始';
    final desc = isError
        ? '请检查网络后重试，搜索条件会为你保留。'
        : _hasFilter
            ? '换个关键词，或扩大时间范围再找找。'
            : '群聊中识别出的任务、文件与日程，会在这里留下记录。';

    // **不再包一层白底卡片**：首页、洞察、群聊的空态都是直接使用
    // `NmStateView`（图标 + 标题 + 说明，整体居中）。这里此前多包了一层
    // 卡片，使历史页的空态与其余页面的观感不一致。
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: NmStateView.empty(
        icon: isError
            ? Icons.refresh
            : _hasFilter
                ? Icons.search
                : Icons.history,
        title: title,
        description: desc,
      ),
    );
  }

  /// 「看回顾」：按日期分组 + 时间轴左线 + AI 每日摘要。
  Widget _reviewList() {
    final groups = _groupByDate();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 摘要加载状态（H5 `.summary-status`）
        if (_summaryLoading || _summaryError)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _summaryLoading ? '正在读取 AI 摘要…' : 'AI 摘要暂不可用，历史记录仍可查看',
                    style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                  ),
                ),
                if (_summaryError)
                  TextButton(
                    onPressed: _loadSummaries,
                    style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                    child: const Text('重试', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
        for (final group in groups)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // H5 `.gap-note`：中间断档 ≥14 天时提示，避免误以为漏数据。
                if (group.gapDays >= 14)
                  Padding(
                    padding: const EdgeInsets.only(left: 24, bottom: 18),
                    child: Text(
                      '中间 ${group.gapDays} 天无已加载记录',
                      style: const TextStyle(fontSize: 12, color: NmTokens.textPlaceholder),
                    ),
                  ),
                // 日期头：圆点 + 标签 + 条数
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: NmTokens.indigo600,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: NmTokens.indigo50,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        group.label,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: NmTokens.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${group.items.length} 条记录',
                        style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                      ),
                    ],
                  ),
                ),
                // 时间轴左线内容区
                Container(
                  margin: const EdgeInsets.only(left: 7),
                  padding: const EdgeInsets.only(left: 18),
                  decoration: const BoxDecoration(
                    border: Border(left: BorderSide(color: NmTokens.indigo50)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (group.summaryText.isNotEmpty) ...[
                        _summaryCard(group),
                        const SizedBox(height: 10),
                      ],
                      for (var i = 0; i < group.items.take(4).length; i++)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: i == group.items.take(4).length - 1 ? 0 : 10,
                          ),
                          child: HistoryRecordCard(
                            record: group.items[i],
                            compact: true,
                            onTap: () => _openDetail(group.items[i]),
                          ),
                        ),
                      if (group.items.length > 4)
                        TextButton(
                          onPressed: () => _viewAllOfDay(group.date),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(double.infinity, 44),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '查看这天全部 ${group.items.length} 条',
                                style: const TextStyle(fontSize: 12),
                              ),
                              const Icon(Icons.chevron_right, size: 14),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// H5 `.ai-summary`：AI 每日摘要卡，浅靛渐变底 + 生成时间。
  Widget _summaryCard(_DateGroup group) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [NmTokens.indigo50, NmTokens.bgCard],
        ),
        border: Border.all(color: NmTokens.purple100),
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.insights, size: 14, color: NmTokens.indigo600),
              const SizedBox(width: 6),
              const Text(
                'AI 每日摘要',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: NmTokens.indigo600,
                ),
              ),
              const Spacer(),
              if (group.summaryGeneratedAt.isNotEmpty)
                Text(
                  group.summaryGeneratedAt,
                  style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            group.summaryText,
            style: const TextStyle(
              fontSize: 14,
              height: 1.8,
              color: NmTokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// 按日期分组。H5 `dateGroups`：倒序、组内含断档天数。
  List<_DateGroup> _groupByDate() {
    final buckets = <String, List<ExtractedItem>>{};
    for (final r in _rows) {
      final day = _HistoryPageState._dayKey(r);
      if (day.isEmpty) continue;
      buckets.putIfAbsent(day, () => []).add(r);
    }
    final days = buckets.keys.toList()..sort((a, b) => b.compareTo(a));
    final keyword = _keywordController.text.trim();

    return [
      for (var i = 0; i < days.length; i++)
        _DateGroup(
          date: days[i],
          label: _HistoryPageState._formatDayLabel(days[i]),
          items: buckets[days[i]]!,
          // H5：断档天数 = 与上一天相差天数 - 1，首组为 0。
          gapDays: i == 0
              ? 0
              : DateTime.parse(days[i - 1])
                      .difference(DateTime.parse(days[i]))
                      .inDays -
                  1,
          // H5：有搜索关键词或类型筛选时不显示摘要（摘要只对完整一天有意义）。
          summaryText: keyword.isEmpty && _type.isEmpty
              ? '${_summariesByDate[days[i]]?['summaryText'] ?? ''}'
              : '',
          summaryGeneratedAt: keyword.isEmpty && _type.isEmpty
              ? _formatSummaryTime('${_summariesByDate[days[i]]?['generatedAt'] ?? ''}')
              : '',
        ),
    ];
  }
}

String _formatSummaryTime(String raw) {
  if (raw.isEmpty) return '';
  return raw.replaceFirst('T', ' ').length >= 16
      ? raw.replaceFirst('T', ' ').substring(0, 16)
      : raw.replaceFirst('T', ' ');
}

/// 一个日期分组。
class _DateGroup {
  const _DateGroup({
    required this.date,
    required this.label,
    required this.items,
    required this.gapDays,
    required this.summaryText,
    required this.summaryGeneratedAt,
  });

  final String date;
  final String label;
  final List<ExtractedItem> items;
  final int gapDays;
  final String summaryText;
  final String summaryGeneratedAt;
}
