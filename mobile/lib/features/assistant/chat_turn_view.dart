import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/nm_models.dart';
import '../../ui/nm_markdown.dart';
import '../../ui/nm_theme.dart';
import '../../ui/nm_tokens.dart';
import 'chat_models.dart';

part 'chat_turn_blocks.dart';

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
    final c = context.nmColors;

    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.9,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: c.surfaceSubtle,
            border: Border.all(color: c.borderHairline),
            borderRadius: BorderRadius.circular(NmTokens.radiusLg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.content.isNotEmpty)
                SelectableText(
                  message.content,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.7,
                    color: c.inkPrimary,
                  ),
                ),
              // 附带的参考文件
              for (final file in message.references) _sentFile(context, file),
            ],
          ),
        ),
      ),
    );
  }

  /// H5 `.sent-file`：文件图标 + 名称 + 来源/大小，上方细分隔线。
  Widget _sentFile(BuildContext context, Map<String, dynamic> file) {
    final c = context.nmColors;
    final name = '${file['name'] ?? file['fileName'] ?? '文件'}';
    final isGenerated = file['source'] == 'GENERATED';
    final size = '${file['size'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.divider)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.surfaceCard,
              border: Border.all(color: c.borderHairline),
              borderRadius: BorderRadius.circular(NmTokens.radiusSm),
            ),
            child: Icon(
              Icons.description_outlined,
              size: 18,
              color: c.brand,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 1.5,
                    color: c.inkPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  size.isNotEmpty
                      ? '${isGenerated ? '助理生成' : '在线文件'} · $size'
                      : (isGenerated ? '助理生成' : '在线文件'),
                  style: TextStyle(fontSize: 11, color: c.inkMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _assistantAnswer(BuildContext context) {
    final c = context.nmColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.auto_awesome, size: 17, color: c.brand),
            const SizedBox(width: NmSpace.xs),
            Text(
              'NeverMiss',
              style: NmTextStyles.label.copyWith(color: c.inkSecondary),
            ),
          ],
        ),
        const SizedBox(height: NmSpace.sm),
        if (turn.thinking != null) _reasoning(context, turn.thinking!),
        if (turn.tools.isNotEmpty) _tools(context, turn.tools),
        if (turn.error != null) _error(context, turn.error!),
        if (turn.text != null) _answerText(context, turn.text!),
        if (turn.text != null && turn.text!.citations.isNotEmpty)
          _sources(context, turn.text!),
        if (turn.text != null && turn.text!.content.isNotEmpty && !turn.text!.streaming)
          _answerActions(context, turn),
      ],
    );
  }

  /// H5 `.answer-error`：红底提示 + 「重试回答」。
  Widget _error(BuildContext context, ErrorMessage error) {
    final c = context.nmColors;
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: c.dangerSoft,
        border: Border.all(color: c.dangerBorder),
        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            error.errorText,
            style: TextStyle(fontSize: 13, height: 1.6, color: c.danger),
          ),
          if (error.retryable)
            TextButton.icon(
              onPressed: () => onRetry?.call(error),
              icon: Icon(Icons.refresh, size: 15, color: c.inkSecondary),
              label: const Text('重试回答', style: TextStyle(fontSize: 13)),
              style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
            ),
        ],
      ),
    );
  }

  Widget _answerText(BuildContext context, AssistantTextMessage text) {
    return NmMarkdown(
      content: text.content,
      onCopyCode: (_) {
        // NmMarkdown 已将代码块文本写入剪贴板，此处仅给轻反馈，绝不覆盖为整篇回答。
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('代码已复制'),
            duration: Duration(seconds: 2),
          ),
        );
      },
      onOpenLink: (href) async {
        await Clipboard.setData(ClipboardData(text: href));
        if (!context.mounted) return;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text('链接已复制：$href'),
            duration: const Duration(seconds: 3),
          ),
        );
      },
    );
  }

  /// H5 `.answer-actions`：复制回答，成功后 1.6 秒显示「已复制」。
  Widget _answerActions(BuildContext context, ChatTurn current) {
    final c = context.nmColors;
    final copied = copiedKey == current.key;
    return Row(
      children: [
        IconButton(
          onPressed: () => onCopyAnswer?.call(current.text!),
          icon: Icon(
            copied ? Icons.check : Icons.copy,
            size: 17,
            color: copied ? c.success : c.inkMuted,
          ),
          tooltip: copied ? '已复制' : '复制回答',
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        ),
      ],
    );
  }
}
