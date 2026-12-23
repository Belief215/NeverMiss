part of 'insights_page.dart';

extension _InsightsSignalBoard on _InsightsPageState {
  /// 页头。H5 `.header` / `.title-row` / `.page-subtitle`。
  /// 移动端不加 padding-top（H5 的 16px 是为避开浏览器视口）。
  Widget _header() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, size: 24, color: NmTokens.purple600),
              const SizedBox(width: 8),
              Text(
                'AI 智能洞察中心',
                style: TextStyle(
                  fontSize: NmTokens.headerTitleSize,
                  fontWeight: NmTokens.headerTitleWeight,
                  color: NmTokens.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Padding(
            padding: EdgeInsets.only(left: 32),
            child: Text(
              '群聊关键信息智能提取',
              style: TextStyle(fontSize: 14, color: NmTokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  /// Today's Signal 信号板。H5 `.signal-board`：紫色实底 + 左侧大数字 +
  /// 右侧两行指标 + 状态点/重试。
  Widget _signalBoard() {
    final stats = _stats;
    final unavailable = _statsLoading || _statsError;
    const placeholder = '—';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NmTokens.purple700,
        borderRadius: BorderRadius.circular(NmTokens.radiusXl),
        border: Border.all(color: NmTokens.purple700),
      ),
      child: Row(
        // 不能用 CrossAxisAlignment.stretch：Row 的高度由子元素决定，
        // 在 NmPage 的 Column 里拿到的是无界高度，stretch 会抛
        // BoxConstraints 断言并导致整块不渲染。两侧各自 mainAxisAlignment
        // 居中即可（H5 的 .signal-board 用 align-items: stretch，
        // 但其子元素自带 justify-content: center，视觉等价）。
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  "TODAY'S SIGNAL",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: NmTokens.purple200,
                  ),
                ),
                const SizedBox(height: 4),
                if (unavailable)
                  const Text(
                    '—',
                    style: TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.w700,
                      height: 1,
                      color: NmTokens.textInverse,
                    ),
                  )
                else
                  NmAnimatedNumber(
                    value: stats?.insights ?? 0,
                    style: const TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.w700,
                      height: 1,
                      color: NmTokens.textInverse,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                const SizedBox(height: 4),
                const Text(
                  '条值得留意的洞察',
                  style: TextStyle(fontSize: 12, color: NmTokens.purple100),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          // H5 `.signal-side`：两行指标 + 状态。
          SizedBox(
            width: 132,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _statRow(
                  '高优先级',
                  // 传**数值**而非已格式化的字符串，才能做数字跳动。
                  // 三个指标都应跳动——此前只有左侧大数字有动画，右侧两个
                  // 是静态文本，属于实现遗漏。
                  value: unavailable ? null : (stats?.highPriority ?? 0),
                  placeholder: placeholder,
                ),
                const SizedBox(height: 6),
                _statRow(
                  '已分析消息',
                  value: unavailable ? null : (stats?.analyzed ?? 0),
                  placeholder: placeholder,
                ),
                const SizedBox(height: 8),
                if (_statsError)
                  GestureDetector(
                    onTap: _reloadStats,
                    child: const Row(
                      children: [
                        Icon(Icons.refresh, size: 14, color: NmTokens.textInverse),
                        SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '统计暂不可用 · 重试',
                            style: TextStyle(fontSize: 10, color: NmTokens.textInverse),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  // H5 `.signal-status`：小圆点 + 文案。
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: NmTokens.purple200,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _statsLoading ? '正在读取统计' : '今日概览',
                        style: const TextStyle(fontSize: 10, color: NmTokens.purple100),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 右侧指标行。数值经 [NmAnimatedNumber] 渲染，因此**三个指标都会跳动**。
  ///
  /// 提取为独立组件 [NmStatRow] 是为了让它可被单独测试——此前它是私有方法，
  /// 只能靠"看真机"发现右侧两个指标没动画。
  Widget _statRow(String label, {required int? value, required String placeholder}) {
    return NmStatRow(label: label, value: value, placeholder: placeholder);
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
      // 保留带图标的空态（H5 也有图标版，但 Flutter 版解释更完整）。
      return const NmStateView.empty(
        icon: Icons.auto_awesome,
        title: '暂无新的洞察',
        description: '当群聊中出现值得关注的任务、文件或日程时，会在这里显示。',
      );
    }

    return Column(
      children: [
        for (var i = 0; i < _tasks.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == _tasks.length - 1 ? 0 : 16),
            child: _insightCard(_tasks[i]),
          ),
      ],
    );
  }

  /// 页面说明卡。与首页「AI 智能驱动」、设置页「你的数据，由你决定」共用
  /// [NmInfoCard]（三者在 H5 里共用同一个渐变 token）。
  Widget _infoCard() {
    return const NmInfoCard(
      icon: Icons.auto_awesome,
      accent: NmTokens.purple600,
      title: '智能过滤已开启',
      description: 'AI 已自动为您提取群聊关键信息，并过滤了无关的闲聊内容。',
    );
  }
}

/// 信号板右侧的指标行：标签 + 数值。
///
/// 数值用 [NmAnimatedNumber] 渲染而不是 [Text]，使**每个指标都参与数字跳动**。
/// 独立成公开组件以便单测——历史缺陷正是"只有大数字有动画、右侧两个是静态
/// 文本"，而私有方法无法被直接断言。
class NmStatRow extends StatelessWidget {
  const NmStatRow({
    super.key,
    required this.label,
    required this.value,
    required this.placeholder,
  });

  final String label;

  /// null 表示统计不可用，显示 [placeholder]。
  final int? value;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    const valueStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      color: NmTokens.textInverse,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 11, color: NmTokens.purple100),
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

/// H5 `PlatformBadge`：平台首字 + 对应色。未知平台显示「群」。
Widget _platformBadge(String platformType) {
  final p = platformVisualOf(platformType);
  final (bg, fg) = switch (p.text) {
    'blue' => (NmTokens.blue100, NmTokens.blue600),
    'green' => (NmTokens.green100, NmTokens.green600),
    _ => (NmTokens.purple100, NmTokens.purple600),
  };
  return Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(NmTokens.radiusXs),
    ),
    child: Text(
      p.label,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg),
    ),
  );
}

/// H5 `getImportanceGradientClass`：≥90 红、≥70 橙、≥50 蓝、其余紫。
List<Color> _importanceGradient(int percentage) {
  if (percentage >= 90) return const [NmTokens.red500, NmTokens.red600];
  if (percentage >= 70) return const [NmTokens.orange400, NmTokens.orange600];
  if (percentage >= 50) return const [NmTokens.blue500, NmTokens.blue600];
  return const [NmTokens.purple500, NmTokens.purple600];
}

/// H5 `getTaskTypeIcon`：DEADLINE→alert、TASK→file、SCHEDULE→日历、
/// FILE→file、其余→trending。
IconData _taskTypeIcon(String itemType) {
  switch (itemType.toUpperCase()) {
    case 'DEADLINE':
      return Icons.error_outline;
    case 'TASK':
      return Icons.insert_drive_file_outlined;
    case 'SCHEDULE':
      return Icons.calendar_today_outlined;
    case 'FILE':
      return Icons.attach_file;
    default:
      return Icons.trending_up;
  }
}

/// H5 `formatTime`：HH:mm。
String _formatTime(DateTime? d) {
  if (d == null) return '';
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// H5 `parseTags`：字符串按逗号拆，数组直接用。
List<String> _parseTags(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  return raw
      .split(',')
      .map((t) => t.trim())
      .where((t) => t.isNotEmpty)
      .toList();
}
