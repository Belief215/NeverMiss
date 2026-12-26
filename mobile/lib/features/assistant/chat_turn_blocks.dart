part of 'chat_turn_view.dart';

extension _ChatTurnBlocks on ChatTurnView {
  /// H5 `.reasoning`：左侧竖线 + 折叠开关 + 展开正文。
  Widget _reasoning(BuildContext context, ThinkingMessage thinking) {
    final c = context.nmColors;
    final streaming = thinking.status == ChatStatus.streaming;
    final seconds = (thinking.durationMs / 1000).round();
    final showSeconds = thinking.durationMs > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: c.borderStrong, width: 2)),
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
                  if (streaming)
                    const _PulseDot()
                  else
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: c.brand,
                        shape: BoxShape.circle,
                      ),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    streaming ? '正在思考' : '思考过程',
                    style: TextStyle(fontSize: 12, color: c.inkSecondary),
                  ),
                  if (showSeconds) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${seconds < 1 ? 1 : seconds} 秒',
                      style: TextStyle(fontSize: 12, color: c.inkMuted),
                    ),
                  ],
                  const Spacer(),
                  AnimatedRotation(
                    turns: thinking.collapsed ? 0 : 0.25,
                    duration: NmTokens.motionFast,
                    child: Icon(
                      Icons.chevron_right,
                      size: 14,
                      color: c.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!thinking.collapsed && thinking.thinkingText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: _ReasoningText(text: thinking.thinkingText),
            ),
        ],
      ),
    );
  }

  /// H5 `.tool-list`：每行图标随状态变化 + 标签 + 摘要。
  Widget _tools(BuildContext context, List<ToolCallMessage> tools) {
    final c = context.nmColors;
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
                        ? c.danger
                        : c.brand,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          tool.label,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.6,
                            color: c.inkSecondary,
                          ),
                        ),
                        if (tool.summary.isNotEmpty)
                          Text(
                            tool.summary,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.6,
                              color: c.inkMuted,
                            ),
                          )
                        else if (tool.toolStatus == ToolStatus.running)
                          Text(
                            '处理中…',
                            style: TextStyle(fontSize: 12, color: c.inkMuted),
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

  /// H5 `.answer-sources`：来源列表，超过 3 条默认只显示前 3 条。
  Widget _sources(BuildContext context, AssistantTextMessage text) {
    final c = context.nmColors;
    final citations = text.citations;
    final expanded = sourcesExpanded;
    const threshold = 3;
    final visible = citations.length <= threshold || expanded
        ? citations
        : citations.take(3).toList();

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.divider)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '相关来源 · ${citations.length}',
            style: TextStyle(fontSize: 11, color: c.inkMuted),
          ),
          const SizedBox(height: 4),
          for (final citation in visible)
            InkWell(
              onTap: () => onCitation?.call(citation),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    Icon(
                      _citationIcon(citation),
                      size: 16,
                      color: c.inkMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${citation['title'] ?? citation['fileName'] ?? '未命名来源'}',
                        maxLines: 2,
                        style: TextStyle(fontSize: 12, color: c.inkSecondary),
                      ),
                    ),
                    _citationBadge(context, citation),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right, size: 14, color: c.inkMuted),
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
                      style: TextStyle(fontSize: 12, color: c.inkMuted),
                    ),
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: expanded ? 0.25 : 0,
                      duration: NmTokens.motionFast,
                      child: Icon(
                        Icons.chevron_right,
                        size: 14,
                        color: c.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 来源类型 → 图标：任务→待办勾选、洞察→趋势、文件→回形针、消息→会话气泡。
  static IconData _citationIcon(Map<String, dynamic> citation) {
    switch (_citationType(citation)) {
      case 'task':
        return Icons.task_alt_rounded;
      case 'insight':
        return Icons.trending_up;
      case 'file':
        return Icons.attach_file;
      case 'message':
        return Icons.forum_outlined;
      default:
        return Icons.article_outlined;
    }
  }

  /// 来源类型 → 中文徽标。未知类型返回 null，避免编造类别。
  static String? _citationLabel(Map<String, dynamic> citation) {
    switch (_citationType(citation)) {
      case 'task':
        return '任务';
      case 'insight':
        return '洞察';
      case 'file':
        return '文件';
      case 'message':
        return '消息';
      default:
        return null;
    }
  }

  static String _citationType(Map<String, dynamic> citation) =>
      '${citation['type'] ?? ''}'.toLowerCase();

  Widget _citationBadge(BuildContext context, Map<String, dynamic> citation) {
    final label = _citationLabel(citation);
    if (label == null) return const SizedBox.shrink();
    final c = context.nmColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: c.surfaceSubtle,
        borderRadius: BorderRadius.circular(NmTokens.radiusXs),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, color: c.inkMuted),
      ),
    );
  }
}

/// 流式思考时的脉冲圆点。对应 H5 `.reasoning-dot.nm-motion-pulse`。
class _PulseDot extends StatelessWidget {
  const _PulseDot();

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return _Pulse(
      child: Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(
          color: c.brand,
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
    : Icons.task_alt_rounded;

/// 限高可滚动的思考链文本。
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
    final c = context.nmColors;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: _reasoningMaxHeight),
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _controller,
          padding: const EdgeInsets.only(right: 8),
          child: SelectableText(
            widget.text,
            style: TextStyle(
              fontSize: 13,
              height: 1.8,
              color: c.inkMuted,
            ),
          ),
        ),
      ),
    );
  }
}
