part of 'chat_turn_view.dart';

extension _ChatTurnBlocks on ChatTurnView {
  /// H5 `.reasoning`：左侧竖线 + 折叠开关 + 展开正文。
  Widget _reasoning(ThinkingMessage thinking) {
    final streaming = thinking.status == ChatStatus.streaming;
    final seconds = (thinking.durationMs / 1000).round();
    final showSeconds = thinking.durationMs > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.only(left: 12),
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: NmTokens.borderLight, width: 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => onToggleThinking?.call(thinking),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  // 流式中显示脉冲圆点；结束后为静止圆点。
                  if (streaming)
                    const _PulseDot()
                  else
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: NmTokens.orange600,
                        shape: BoxShape.circle,
                      ),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    streaming ? '正在思考' : '思考过程',
                    style: const TextStyle(fontSize: 12, color: NmTokens.textSecondary),
                  ),
                  if (showSeconds) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${seconds < 1 ? 1 : seconds} 秒',
                      style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                    ),
                  ],
                  const Spacer(),
                  // H5 `.reasoning-arrow.is-open`：展开时旋转 90°。
                  AnimatedRotation(
                    turns: thinking.collapsed ? 0 : 0.25,
                    duration: NmTokens.motionFast,
                    child: const Icon(Icons.chevron_right,
                        size: 14, color: NmTokens.textMuted),
                  ),
                ],
              ),
            ),
          ),
          if (!thinking.collapsed && thinking.thinkingText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              // **思考链限高 + 内部滚动**：大规模思考时会输出很长一段，
              // 不限制会把整条回答挤到屏幕外（H5 在这里没有限制，属于改进）。
              // 用 maxHeight 约束 + 自身滚动条，既能看到思考过程，
              // 又不会淹没正文。
              child: _ReasoningText(text: thinking.thinkingText),
            ),
        ],
      ),
    );
  }

  /// H5 `.tool-list`：每行图标随状态变化 + 标签 + 摘要。
  Widget _tools(List<ToolCallMessage> tools) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          for (final tool in tools)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    switch (tool.toolStatus) {
                      ToolStatus.failed => Icons.error_outline,
                      ToolStatus.running => Icons.bolt,
                      ToolStatus.success => Icons.check,
                    },
                    size: 14,
                    color: tool.toolStatus == ToolStatus.failed
                        ? NmTokens.red600
                        : NmTokens.orange700,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          tool.label,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.6,
                            color: NmTokens.textSecondary,
                          ),
                        ),
                        if (tool.summary.isNotEmpty)
                          Text(
                            tool.summary,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.6,
                              color: NmTokens.textMuted,
                            ),
                          )
                        else if (tool.toolStatus == ToolStatus.running)
                          const Text(
                            '处理中…',
                            style: TextStyle(fontSize: 12, color: NmTokens.textMuted),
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

  /// H5 `.answer-sources`：来源列表，**超过 3 条默认只显示前 3 条**。
  Widget _sources(AssistantTextMessage text) {
    final citations = text.citations;
    final expanded = sourcesExpanded;
    const threshold = 3;
    final visible =
        citations.length <= threshold || expanded ? citations : citations.take(3).toList();

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: NmTokens.borderSoft)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '相关来源 · ${citations.length}',
            style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
          ),
          const SizedBox(height: 4),
          for (final citation in visible)
            InkWell(
              onTap: () => onCitation?.call(citation),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    // 图标按来源**真实类型**区分。此前一律用文件图标，
                    // 洞察条目也被画成文件，用户无法分辨来源性质。
                    Icon(
                      _citationIcon(citation),
                      size: 16,
                      color: NmTokens.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${citation['title'] ?? citation['fileName'] ?? '来源'}',
                        maxLines: 2,
                        style: const TextStyle(fontSize: 12, color: NmTokens.textSecondary),
                      ),
                    ),
                    // 类型徽标：让「任务 / 洞察 / 文件」在来源列表里可读，
                    // 而不是只能靠标题猜。
                    _citationBadge(citation),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right, size: 14, color: NmTokens.textMuted),
                  ],
                ),
              ),
            ),
          if (citations.length > threshold)
            InkWell(
              onTap: onToggleSources,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Row(
                  children: [
                    Text(
                      expanded ? '收起来源' : '展开全部 ${citations.length} 条来源',
                      style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                    ),
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: expanded ? 0.25 : 0,
                      duration: NmTokens.motionFast,
                      child: const Icon(Icons.chevron_right,
                          size: 14, color: NmTokens.textMuted),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 来源类型 → 图标。取值来自 Python 侧 `_collect_citations`
  /// （`task` / `file` / `insight`），与洞察页 `_taskTypeIcon` 语义保持一致：
  /// 任务→文件、洞察→趋势、文件→回形针。
  static IconData _citationIcon(Map<String, dynamic> citation) {
    switch (_citationType(citation)) {
      case 'task':
        return Icons.insert_drive_file_outlined;
      case 'insight':
        return Icons.trending_up;
      case 'file':
        return Icons.attach_file;
      default:
        return Icons.description_outlined;
    }
  }

  /// 来源类型 → 中文徽标。未知类型返回 null（不显示徽标），
  /// 避免为无法识别的来源编造一个类别。
  static String? _citationLabel(Map<String, dynamic> citation) {
    switch (_citationType(citation)) {
      case 'task':
        return '任务';
      case 'insight':
        return '洞察';
      case 'file':
        return '文件';
      default:
        return null;
    }
  }

  static String _citationType(Map<String, dynamic> citation) =>
      '${citation['type'] ?? ''}'.toLowerCase();

  Widget _citationBadge(Map<String, dynamic> citation) {
    final label = _citationLabel(citation);
    if (label == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: NmTokens.surfaceMuted,
        borderRadius: BorderRadius.circular(NmTokens.radiusXs),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 10, color: NmTokens.textMuted),
      ),
    );
  }
}

/// 流式思考时的脉冲圆点。对应 H5 `.reasoning-dot.nm-motion-pulse`。
class _PulseDot extends StatelessWidget {
  const _PulseDot();

  @override
  Widget build(BuildContext context) {
    return _Pulse(
      child: Container(
        width: 6,
        height: 6,
        decoration: const BoxDecoration(
          color: NmTokens.orange600,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});

  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // H5 `nmPulseBreathe`：opacity 0.6 ↔ 1。
    return FadeTransition(
      opacity: Tween<double>(begin: 0.6, end: 1).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: widget.child,
    );
  }
}

/// 空态引导提示词。对应 H5 的 `prompts`。
const List<String> kChatStarterPrompts = [
  '今天有哪些重要任务？',
  '最近收到了哪些文件？',
];

/// 洞察类型图标复用（供来源行显示类型图标）。
IconData sourceTypeIcon(String type) => InsightTypeMeta.of(type).label == '文件'
    ? Icons.description_outlined
    : Icons.insert_drive_file_outlined;

/// 限高可滚动的思考链文本。
///
/// 独立成 StatefulWidget 是因为 `Scrollbar(thumbVisibility: true)`
/// **必须配一个 ScrollController**，否则运行时断言失败——这不是可选项，
/// 早先的写法会在真机上直接报错。
class _ReasoningText extends StatefulWidget {
  const _ReasoningText({required this.text});

  final String text;

  @override
  State<_ReasoningText> createState() => _ReasoningTextState();
}

class _ReasoningTextState extends State<_ReasoningText> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: _reasoningMaxHeight),
      child: Scrollbar(
        controller: _controller,
        // 常显滚动条，让"这里还能往下看"可见（否则用户不知道被截断）。
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _controller,
          padding: const EdgeInsets.only(right: 8),
          child: SelectableText(
            widget.text,
            style: const TextStyle(
              fontSize: 13,
              height: 1.8,
              color: NmTokens.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
