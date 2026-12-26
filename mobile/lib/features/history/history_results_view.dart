part of 'history_page.dart';

extension _HistoryResultsView on _HistoryPageState {
  Widget _body() {
    if (_loading) return _skeleton();
    if (_error.isNotEmpty || _rows.isEmpty) return _emptyState();

    final c = context.nmColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_mode == 'find')
          // 条目之间不加间距，视觉分隔由每条自己的下分隔线承担。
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
        if (_truncated)
          Padding(
            padding: const EdgeInsets.only(top: NmSpace.md),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: _loadingMore
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.brand,
                        ),
                      )
                    : Text('加载更多（已展示 ${_rows.length} / $_total 条）'),
              ),
            ),
          )
        else
          SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                NmSpace.md,
                NmSpace.lg,
                NmSpace.md,
                NmSpace.xs,
              ),
              child: Text(
                '已展示当前范围内的全部记录',
                textAlign: TextAlign.center,
                style: NmTextStyles.caption.copyWith(color: c.inkPlaceholder),
              ),
            ),
          ),
      ],
    );
  }

  /// 骨架屏：3 张占位卡 + `NmPulseBreath` 呼吸脉冲。
  Widget _skeleton() {
    final c = context.nmColors;
    return Column(
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == 2 ? 0 : NmSpace.sm),
            child: NmPulseBreath(
              child: HistorySkeletonCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: c.surfaceSubtle,
                        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                      ),
                    ),
                    const SizedBox(width: NmSpace.sm),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          HistorySkeletonBar(height: 16, widthFactor: 0.75),
                          HistorySkeletonBar(
                            height: 12,
                            widthFactor: 1,
                            marginTop: 14,
                          ),
                          HistorySkeletonBar(
                            height: 10,
                            widthFactor: 0.5,
                            marginTop: 14,
                          ),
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

  /// 空态 / 错误态：复用 `NmStateView`，错误态提供重试按钮。
  Widget _emptyState() {
    if (_error.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: NmSpace.lg),
        child: NmStateView.error(
          title: '记录暂时没有加载出来',
          description: '请检查网络后重试，搜索条件会为你保留。',
          onRetry: _load,
          retryLabel: '重新加载',
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: NmSpace.lg),
      child: NmStateView.empty(
        icon: _hasFilter ? Icons.search_rounded : Icons.history_rounded,
        title: _hasFilter ? '没有找到匹配内容' : '你的工作记忆，从这里开始',
        description: _hasFilter
            ? '换个关键词，或扩大时间范围再找找。'
            : '群聊中识别出的任务、文件与日程，会在这里留下记录。',
      ),
    );
  }

  /// 「看回顾」：按日期分组 + 品牌时间轴左线 + AI 每日摘要。
  Widget _reviewList() {
    final c = context.nmColors;
    final groups = _groupByDate();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_summaryLoading || _summaryError)
          Padding(
            padding: const EdgeInsets.only(bottom: NmSpace.sm),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _summaryLoading ? '正在读取 AI 摘要…' : 'AI 摘要暂不可用，历史记录仍可查看',
                    style: NmTextStyles.caption.copyWith(color: c.inkMuted),
                  ),
                ),
                if (_summaryError)
                  TextButton(
                    onPressed: _loadSummaries,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, NmTokens.touchTarget),
                    ),
                    child: const Text('重试', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
        for (final group in groups)
          Padding(
            padding: const EdgeInsets.only(bottom: NmSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (group.gapDays >= 14)
                  Padding(
                    padding: const EdgeInsets.only(
                      left: NmSpace.xl,
                      bottom: NmSpace.md,
                    ),
                    child: Text(
                      '中间 ${group.gapDays} 天无已加载记录',
                      style: NmTextStyles.caption.copyWith(
                        color: c.inkPlaceholder,
                      ),
                    ),
                  ),
                // 日期头：圆点 + 标签 + 条数徽章
                Padding(
                  padding: const EdgeInsets.only(bottom: NmSpace.sm),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: c.brand,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: c.brandSoft, spreadRadius: 4),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          group.label,
                          style: NmTextStyles.cardTitle.copyWith(
                            color: c.inkPrimary,
                          ),
                        ),
                      ),
                      NmBadge(
                        label: '${group.items.length} 条记录',
                        tone: NmBadgeTone.neutral,
                        compact: true,
                      ),
                    ],
                  ),
                ),
                // 时间轴左线内容区
                Container(
                  margin: const EdgeInsets.only(left: 7),
                  padding: const EdgeInsets.only(left: 18),
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: c.brandBorder)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (group.summaryText.isNotEmpty) ...[
                        _summaryCard(group),
                        const SizedBox(height: NmSpace.sm),
                      ],
                      for (var i = 0; i < group.items.take(4).length; i++)
                        HistoryRecordCard(
                          record: group.items[i],
                          compact: true,
                          onTap: () => _openDetail(group.items[i]),
                        ),
                      if (group.items.length > 4)
                        TextButton(
                          onPressed: () => _viewAllOfDay(group.date),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(
                              double.infinity,
                              NmTokens.touchTarget,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '查看这天全部 ${group.items.length} 条',
                                style: NmTextStyles.label.copyWith(
                                  color: c.brand,
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 16,
                                color: c.brand,
                              ),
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

  /// AI 每日摘要卡：统一白底品牌细框 + 钴蓝图标，退役紫靛渐变。
  Widget _summaryCard(_DateGroup group) {
    final c = context.nmColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(NmSpace.md),
      decoration: BoxDecoration(
        color: c.surfaceCard,
        border: Border.all(color: c.brandBorder),
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        boxShadow: NmTokens.shadowSubtle,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.brandSoft,
                  borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                ),
                child: Icon(Icons.auto_awesome, size: 13, color: c.brand),
              ),
              const SizedBox(width: NmSpace.xs),
              Text(
                'AI 每日摘要',
                style: NmTextStyles.label.copyWith(
                  fontSize: 13,
                  color: c.brand,
                ),
              ),
              const Spacer(),
              if (group.summaryGeneratedAt.isNotEmpty)
                Text(
                  group.summaryGeneratedAt,
                  style: NmTextStyles.caption.copyWith(
                    fontSize: 11,
                    color: c.inkMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: NmSpace.sm),
          Text(
            group.summaryText,
            style: NmTextStyles.body.copyWith(
              height: 1.72,
              color: c.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// 按日期分组：倒序、组内含断档天数。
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
          gapDays: i == 0
              ? 0
              : DateTime.parse(days[i - 1])
                      .difference(DateTime.parse(days[i]))
                      .inDays -
                  1,
          summaryText: keyword.isEmpty && _type.isEmpty
              ? '${_summariesByDate[days[i]]?['summaryText'] ?? ''}'
              : '',
          summaryGeneratedAt: keyword.isEmpty && _type.isEmpty
              ? _formatSummaryTime(
                  '${_summariesByDate[days[i]]?['generatedAt'] ?? ''}',
                )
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
