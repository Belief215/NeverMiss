import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/nm_models.dart';
import '../../ui/nm_markdown.dart';
import '../../ui/nm_tokens.dart';
import 'chat_models.dart';

/// 思考链展开时的最大高度。
///
/// H5 未设限制，导致长思考会把正文挤出视口；这里是刻意改进：
/// 超过该高度后思考链自身滚动，正文始终可见。
const double _reasoningMaxHeight = 260;

/// 一个对话回合的渲染。对应 H5 `ChatMessageList.vue` 的回合部分。
///
/// **回合而不是逐条消息**：助理的一次回答由思考链、工具调用、正文、可能的错误
/// 共同构成，H5 把它们合成一个视觉整体（`turns` computed），而不是每类各占一行。
///
/// 逐项对齐 H5 的呈现规则：
/// - 用户消息：右对齐、浅灰气泡、可选中；附带的参考文件列在气泡内。
/// - 助理回答：左对齐、无气泡、顶部「NeverMiss」标识行。
/// - 思考链：左侧 2px 竖线，折叠开关含**脉冲圆点**（流式中）、时长、
///   旋转箭头；展开显示正文。
/// - 工具调用：图标随状态变化（失败红/进行中闪电/成功对勾）+ 标签 + 摘要。
/// - 来源：**超过 3 条默认只显示前 3 条**，可展开/收起。
/// - 正文完成后显示**复制回答**按钮，复制后 1.6 秒内显示「已复制」。
class ChatTurnView extends StatelessWidget {
  const ChatTurnView({
    super.key,
    required this.turn,
    this.onToggleThinking,
    this.onRetry,
    this.onCitation,
    this.onCopyAnswer,
    this.copiedKey,
    this.sourcesExpanded = false,
    this.onToggleSources,
  });

  final ChatTurn turn;
  final void Function(ThinkingMessage thinking)? onToggleThinking;
  final void Function(ErrorMessage error)? onRetry;
  final void Function(Map<String, dynamic> citation)? onCitation;

  /// 触发复制；父级负责写剪贴板与计时。
  final void Function(AssistantTextMessage text)? onCopyAnswer;

  /// 当前处于「已复制」状态的回合 key。
  final String? copiedKey;

  /// 来源是否已展开。**由父级持有**——组件本身无状态，否则改了 Set 却不
  /// setState，界面不会刷新（这正是"展开来源点不开"的根因）。
  final bool sourcesExpanded;

  /// 切换来源展开。父级负责 setState。
  final VoidCallback? onToggleSources;

  @override
  Widget build(BuildContext context) {
    if (turn.role == ChatRole.user) return _userBubble(context);
    return _assistantAnswer(context);
  }

  Widget _userBubble(BuildContext context) {
    final message = turn.user;
    if (message == null) return const SizedBox.shrink();

    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.9,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: NmTokens.bgSoft,
            border: Border.all(color: NmTokens.borderSoft),
            borderRadius: BorderRadius.circular(NmTokens.radiusLg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.content.isNotEmpty)
                SelectableText(
                  message.content,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.7,
                    color: NmTokens.textPrimary,
                  ),
                ),
              // 附带的参考文件
              for (final file in message.references) _sentFile(file),
            ],
          ),
        ),
      ),
    );
  }

  /// H5 `.sent-file`：文件图标 + 名称 + 来源/大小，上方细分隔线。
  Widget _sentFile(Map<String, dynamic> file) {
    final name = '${file['name'] ?? file['fileName'] ?? '文件'}';
    final isGenerated = file['source'] == 'GENERATED';
    final size = '${file['size'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: NmTokens.borderLight)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: NmTokens.bgCard,
              border: Border.all(color: NmTokens.borderSoft),
              borderRadius: BorderRadius.circular(NmTokens.radiusSm),
            ),
            child: const Icon(Icons.description_outlined,
                size: 19, color: NmTokens.orange700),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 1.5,
                    color: NmTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isGenerated ? '助理生成' : '在线文件',
                  style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                ),
                if (size.isNotEmpty)
                  Text(size, style: const TextStyle(fontSize: 11, color: NmTokens.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _assistantAnswer(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // H5 `.answer-heading`：助理标识行
        const Row(
          children: [
            Icon(Icons.chat_bubble_outline, size: 19, color: NmTokens.orange600),
            SizedBox(width: 8),
            Text(
              'NeverMiss',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: NmTokens.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (turn.thinking != null) _reasoning(turn.thinking!),
        if (turn.tools.isNotEmpty) _tools(turn.tools),
        if (turn.error != null) _error(turn.error!),
        if (turn.text != null) _answerText(turn.text!),
        if (turn.text != null && turn.text!.citations.isNotEmpty)
          _sources(turn.text!),
        if (turn.text != null && turn.text!.content.isNotEmpty && !turn.text!.streaming)
          _answerActions(turn),
      ],
    );
  }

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

  /// H5 `.answer-error`：红底提示 + 「重试回答」。
  Widget _error(ErrorMessage error) {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: NmTokens.red50,
        border: Border.all(color: NmTokens.red100),
        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            error.errorText,
            style: const TextStyle(fontSize: 13, height: 1.6, color: NmTokens.red700),
          ),
          if (error.retryable)
            TextButton.icon(
              onPressed: () => onRetry?.call(error),
              icon: const Icon(Icons.refresh, size: 15, color: NmTokens.textSecondary),
              label: const Text('重试回答', style: TextStyle(fontSize: 13)),
              style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
            ),
        ],
      ),
    );
  }

  Widget _answerText(AssistantTextMessage text) {
    return NmMarkdown(
      content: text.content,
      onCopyCode: (_) => Clipboard.setData(ClipboardData(text: text.content)),
      onOpenLink: (_) {
        // 链接打开由调用方注入（见 NmMarkdown 的说明）；此处不自行跳转。
      },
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

  /// H5 `.answer-actions`：复制回答，成功后 1.6 秒显示「已复制」。
  Widget _answerActions(ChatTurn current) {
    final copied = copiedKey == current.key;
    return Row(
      children: [
        IconButton(
          onPressed: () => onCopyAnswer?.call(current.text!),
          icon: Icon(
            copied ? Icons.check : Icons.copy,
            size: 17,
            color: NmTokens.textMuted,
          ),
          tooltip: copied ? '已复制' : '复制回答',
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        ),
      ],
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
