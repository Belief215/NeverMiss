part of 'home_page.dart';

extension _HomeHeaderSummary on _HomePageState {
  // ---------------------------------------------------------------------------
  // 1) 统一页头（M4-1 样板：NmPageHeader + 右侧紧凑日历徽章）
  // ---------------------------------------------------------------------------
  Widget _header() {
    return NmPageHeader(
      title: '每日简报',
      subtitle: _formattedDate,
      trailing: _dateMark(),
    );
  }

  /// 紧凑日期徽章：替代旧版 48×48 无交互渐变方块，轻盈呈现当月日历日。
  Widget _dateMark() {
    final c = context.nmColors;
    final now = DateTime.now();
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: c.surfaceCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        border: Border.all(color: c.borderHairline),
        boxShadow: NmTokens.shadowSubtle,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            height: 13,
            width: double.infinity,
            color: c.brandSoft,
            alignment: Alignment.center,
            child: Text(
              '${now.month}月',
              style: NmTextStyles.micro.copyWith(
                fontSize: 9,
                letterSpacing: 0,
                color: c.brand,
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                '${now.day}',
                style: NmTextStyles.cardTitle.copyWith(
                  fontSize: 16,
                  height: 1,
                  color: c.inkPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2) Today / Workspace 信号概览卡（三列等宽数字指标，保留 TODAY / WORKSPACE 契约）
  // ---------------------------------------------------------------------------
  Widget _todaySignalRow() {
    final c = context.nmColors;
    final taskUnavailable = _tasksLoading || _tasksError.isNotEmpty;
    final fileUnavailable = _filesLoading || _filesError.isNotEmpty;
    final taskText = taskUnavailable ? '—' : '${_tasks.length}';
    final urgentText = taskUnavailable ? '—' : '$_urgentCount';
    final fileText = fileUnavailable ? '—' : '${_files.length}';

    final (statusLabel, statusTone) = _tasksLoading
        ? ('整理中', NmBadgeTone.brand)
        : _tasksError.isNotEmpty
            ? ('待办暂不可用', NmBadgeTone.warning)
            : _urgentCount > 0
                ? ('$_urgentCount 项紧急', NmBadgeTone.danger)
                : ('暂无紧急', NmBadgeTone.success);

    return NmCard(
      margin: const EdgeInsets.only(bottom: NmSpace.md),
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
                  '今日工作台',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: NmTextStyles.label.copyWith(color: c.brand),
                ),
              ),
              const SizedBox(width: NmSpace.xs),
              NmBadge(
                label: statusLabel,
                tone: statusTone,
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
              children: [
                Expanded(
                  child: _signalMetric(
                    label: '今日待办',
                    value: taskText,
                    valueColor: c.inkPrimary,
                  ),
                ),
                VerticalDivider(width: 1, thickness: 1, color: c.divider),
                Expanded(
                  child: _signalMetric(
                    label: '紧急关注',
                    value: urgentText,
                    valueColor: !taskUnavailable && _urgentCount > 0
                        ? c.danger
                        : c.inkPrimary,
                  ),
                ),
                VerticalDivider(width: 1, thickness: 1, color: c.divider),
                Expanded(
                  child: _signalMetric(
                    label: '今日文件',
                    value: fileText,
                    valueColor: c.inkPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _signalMetric({
    required String label,
    required String value,
    required Color valueColor,
  }) {
    final c = context.nmColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: NmTextStyles.metric.copyWith(color: valueColor),
        ),
        const SizedBox(height: NmSpace.xxs),
        Text(
          label,
          style: NmTextStyles.caption.copyWith(color: c.inkMuted),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3) AI 每日总结卡（高可读纯白编辑卡片 + 顶部 3px 钴蓝细强调条，退役旧版蓝紫光斑大色块）
  // ---------------------------------------------------------------------------
  Widget _summaryCard() {
    final c = context.nmColors;
    final statusTone = _summaryLoading
        ? NmBadgeTone.brand
        : _summaryError.isNotEmpty
            ? NmBadgeTone.danger
            : (_summary != null && _summary!.today && _summary!.status == 2)
                ? NmBadgeTone.success
                : NmBadgeTone.neutral;

    return Container(
      margin: const EdgeInsets.only(bottom: NmSpace.xl),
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
            padding: const EdgeInsets.fromLTRB(
              NmSpace.md,
              NmSpace.md,
              NmSpace.md,
              NmSpace.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.brandSoft,
                        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                      ),
                      child: Icon(
                        Icons.auto_awesome,
                        size: 15,
                        color: c.brand,
                      ),
                    ),
                    const SizedBox(width: NmSpace.xs),
                    Expanded(
                      child: Text(
                        'AI 每日总结',
                        style: NmTextStyles.cardTitle.copyWith(
                          color: c.inkPrimary,
                        ),
                      ),
                    ),
                    NmBadge(
                      label: _summaryStatusText,
                      tone: statusTone,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: NmSpace.sm),
                Text(
                  _summaryLoading
                      ? '正在整理今日摘要...'
                      : _summaryError.isNotEmpty
                          ? _summaryError
                          : _summaryText,
                  maxLines: _summaryExpanded ? null : 4,
                  overflow: _summaryExpanded ? null : TextOverflow.ellipsis,
                  style: NmTextStyles.body.copyWith(
                    fontSize: 14.5,
                    height: 1.72,
                    color: _summaryError.isNotEmpty ? c.danger : c.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (_showToggle) ...[
            Divider(height: 1, color: c.divider),
            InkWell(
              onTap: () => _update(() {
                _summaryToggledByUser = true;
                _summaryExpanded = !_summaryExpanded;
              }),
              child: Container(
                constraints: const BoxConstraints(
                  minHeight: NmTokens.touchTarget,
                ),
                padding: const EdgeInsets.symmetric(horizontal: NmSpace.md),
                child: Row(
                  children: [
                    Text(
                      _summaryExpanded ? '收起' : '查看完整总结',
                      style: NmTextStyles.bodyStrong.copyWith(
                        fontSize: 13,
                        color: c.brand,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      _summaryExpanded ? Icons.expand_less : Icons.expand_more,
                      size: 18,
                      color: c.brand,
                    ),
                  ],
                ),
              ),
            ),
          ] else if (_canGenerateSummary) ...[
            Divider(height: 1, color: c.divider),
            InkWell(
              onTap: _generatingSummary ? null : _generateDailySummary,
              child: Container(
                constraints: const BoxConstraints(
                  minHeight: NmTokens.touchTarget,
                ),
                padding: const EdgeInsets.symmetric(horizontal: NmSpace.md),
                child: Row(
                  children: [
                    if (_generatingSummary)
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.brand,
                        ),
                      )
                    else
                      Icon(Icons.auto_awesome, size: 15, color: c.brand),
                    const SizedBox(width: NmSpace.xs),
                    Text(
                      _generatingSummary ? '正在生成今日总结…' : '立即生成今日总结',
                      style: NmTextStyles.bodyStrong.copyWith(
                        fontSize: 13,
                        color: c.brand,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: c.brand,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
