part of 'insights_page.dart';

extension _InsightsSignalBoard on _InsightsPageState {
  /// 统一页头（复用 `NmPageHeader`）。
  Widget _header() {
    return const NmPageHeader(
      title: 'AI 智能洞察中心',
      subtitle: '群聊关键信息智能提取',
    );
  }

  /// Today's Signal 信号板（M4-2a：退役纯紫实底块，收敛为克制白底抬升卡 + 顶细品牌条）。
  ///
  /// 保留三项指标的 [NmAnimatedNumber] 跳动动画与错误态重试入口。
  Widget _signalBoard() {
    final c = context.nmColors;
    final stats = _stats;
    final unavailable = _statsLoading || _statsError;
    const placeholder = '—';

    return Container(
      key: const ValueKey('insights-signal-board'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: c.surfaceCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        border: Border.all(color: c.brandBorder),
        boxShadow: NmTokens.shadowSubtle,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 3,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [c.brand, NmTokens.indigo500],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(NmSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: c.brand,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '今日信号',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NmTextStyles.label.copyWith(color: c.brand),
                      ),
                    ),
                    const SizedBox(width: NmSpace.xs),
                    if (_statsError)
                      GestureDetector(
                        onTap: _reloadStats,
                        child: const NmBadge(
                          label: '统计异常 · 重试',
                          tone: NmBadgeTone.danger,
                          icon: Icons.refresh_rounded,
                          compact: true,
                        ),
                      )
                    else
                      NmBadge(
                        label: _statsLoading ? '读取统计中' : '今日概览',
                        tone: _statsLoading
                            ? NmBadgeTone.brand
                            : NmBadgeTone.neutral,
                        showDot: true,
                        compact: true,
                      ),
                  ],
                ),
                const SizedBox(height: NmSpace.sm),
                Divider(height: 1, color: c.divider),
                const SizedBox(height: NmSpace.sm),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (unavailable)
                              Text(
                                placeholder,
                                style: NmTextStyles.displayMetric.copyWith(
                                  fontSize: 36,
                                  color: c.inkPrimary,
                                ),
                              )
                            else
                              NmAnimatedNumber(
                                value: stats?.insights ?? 0,
                                style: NmTextStyles.displayMetric.copyWith(
                                  fontSize: 36,
                                  color: c.inkPrimary,
                                ),
                              ),
                            const SizedBox(height: NmSpace.xxs),
                            Text(
                              '条值得留意的洞察',
                              style: NmTextStyles.caption.copyWith(
                                color: c.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      VerticalDivider(width: 24, thickness: 1, color: c.divider),
                      SizedBox(
                        width: 132,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _statRow(
                              '高优先级',
                              value: unavailable ? null : (stats?.highPriority ?? 0),
                              placeholder: placeholder,
                              highlightColor: !unavailable &&
                                      (stats?.highPriority ?? 0) > 0
                                  ? c.danger
                                  : null,
                            ),
                            const SizedBox(height: NmSpace.xs),
                            _statRow(
                              '已分析消息',
                              value: unavailable ? null : (stats?.analyzed ?? 0),
                              placeholder: placeholder,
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
      ),
    );
  }

  Widget _statRow(
    String label, {
    required int? value,
    required String placeholder,
    Color? highlightColor,
  }) {
    return NmStatRow(
      label: label,
      value: value,
      placeholder: placeholder,
      valueColor: highlightColor,
    );
  }

  Widget _list() {
    if (_loading) {
      return const NmStateView.loading(title: '加载中…');
    }
    if (_listError) {
      return NmStateView.error(
        title: '信号暂时没有加载出来',
        onRetry: _load,
        retryLabel: '重新加载',
      );
    }
    if (_tasks.isEmpty) {
      return const NmStateView.empty(
        icon: Icons.auto_awesome_outlined,
        title: '暂无新的洞察',
        description: '当群聊中出现值得关注的任务、文件或日程时，会在这里显示。',
      );
    }

    final c = context.nmColors;
    return Column(
      children: [
        for (var i = 0; i < _tasks.length; i++)
          Padding(
            padding: EdgeInsets.only(
              bottom: i == _tasks.length - 1 ? 0 : NmSpace.md,
            ),
            child: NmSwipeAction(
              actionLabel: '标记处理',
              actionIcon: Icons.check_rounded,
              actionColor: c.brand,
              threshold: -84,
              radius: NmTokens.radiusLg,
              groupController: _swipeGroup,
              itemKey: _tasks[i].id ?? i,
              onAction: _archiving.contains('${_tasks[i].id}')
                  ? null
                  : () => _archive(_tasks[i]),
              child: _insightCard(_tasks[i]),
            ),
          ),
        if (_hasMore)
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
                    : Text('加载更多（已展示 ${_tasks.length} / $_total 条）'),
              ),
            ),
          ),
      ],
    );
  }
}

/// 信号板右侧指标行：标签 + 数值（参与 [NmAnimatedNumber] 跳动）。
class NmStatRow extends StatelessWidget {
  const NmStatRow({
    super.key,
    required this.label,
    required this.value,
    required this.placeholder,
    this.valueColor,
  });

  final String label;

  /// null 表示统计不可用，显示 [placeholder]。
  final int? value;
  final String placeholder;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    final valueStyle = NmTextStyles.cardTitle.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: valueColor ?? c.inkPrimary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: NmTextStyles.caption.copyWith(color: c.inkMuted),
          ),
        ),
        if (value == null)
          Text(placeholder, style: valueStyle)
        else
          NmAnimatedNumber(value: value!, style: valueStyle),
      ],
    );
  }
}

/// 平台首字微徽章。
Widget _platformBadge(BuildContext context, String platformType) {
  final c = context.nmColors;
  final p = platformVisualOf(platformType);
  final (bg, fg) = switch (p.text) {
    'blue' => (c.brandSoft, c.brand),
    'green' => (c.successSoft, c.success),
    _ => (c.surfaceSubtle, c.inkSecondary),
  };
  return Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(NmTokens.radiusSm),
    ),
    child: Text(
      p.label,
      style: NmTextStyles.micro.copyWith(
        fontSize: 10,
        letterSpacing: 0,
        color: fg,
      ),
    ),
  );
}

/// 重要度语义视觉（≥90 紧急红、≥70 预警琥珀、≥50 品牌钴蓝、其余中性）。
({Color bg, Color fg}) _importanceTone(NmColors c, int percentage) {
  if (percentage >= 90) return (bg: c.dangerSoft, fg: c.danger);
  if (percentage >= 70) return (bg: c.warningSoft, fg: c.warning);
  if (percentage >= 50) return (bg: c.brandSoft, fg: c.brand);
  return (bg: c.surfaceSubtle, fg: c.inkSecondary);
}

IconData _taskTypeIcon(String itemType) {
  switch (itemType.toUpperCase()) {
    case 'DEADLINE':
      return Icons.error_outline;
    case 'TASK':
      return Icons.task_alt_rounded;
    case 'SCHEDULE':
      return Icons.calendar_today_outlined;
    case 'FILE':
      return Icons.attach_file;
    default:
      return Icons.trending_up;
  }
}

String _formatTime(DateTime? d) {
  if (d == null) return '';
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

List<String> _parseTags(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  return raw
      .split(',')
      .map((t) => t.trim())
      .where((t) => t.isNotEmpty)
      .toList();
}
