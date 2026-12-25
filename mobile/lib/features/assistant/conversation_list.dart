import 'package:flutter/material.dart';

import '../../ui/nm_context_menu.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';
import 'chat_models.dart';

/// 一个会话条目（来自 `/api/assistant/conversations`）。
class ConversationItem {
  const ConversationItem({
    required this.id,
    required this.title,
    required this.lastMessageAt,
    required this.messageCount,
  });

  final String id;
  final String title;
  final DateTime? lastMessageAt;
  final int messageCount;

  static ConversationItem fromJson(Map<String, dynamic> json) {
    return ConversationItem(
      id: '${json['conversationId'] ?? ''}',
      title: '${json['title'] ?? ''}'.trim().isEmpty
          ? '未命名对话'
          : '${json['title']}',
      lastMessageAt: json['lastMessageAt'] == null
          ? null
          : DateTime.tryParse('${json['lastMessageAt']}'),
      messageCount: json['messageCount'] is int ? json['messageCount'] as int : 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'conversationId': id,
        'title': title,
        'lastMessageAt': lastMessageAt?.toIso8601String(),
        'messageCount': messageCount,
      };

  String get timeAgo => conversationTimeAgo(lastMessageAt);
}

/// 会话分组（今天 / 昨天 / 更早）。
class ConversationGroup {
  const ConversationGroup({required this.label, required this.items});
  final String label;
  final List<ConversationItem> items;
}

/// 按时间分组：今天 / 昨天 / 上周 / 过去 30 天 / 更早，空组不出现。
List<ConversationGroup> groupConversations(List<ConversationItem> items) {
  final buckets = <String, List<ConversationItem>>{};
  for (final item in items) {
    buckets.putIfAbsent(conversationGroupLabel(item.lastMessageAt), () => []).add(item);
  }
  return [
    for (final label in kConversationGroupOrder)
      if ((buckets[label] ?? const []).isNotEmpty)
        ConversationGroup(label: label, items: buckets[label]!),
  ];
}

/// 会话列表（M4-2a：按分组收进纯白发丝边 `NmCard` + 品牌钴蓝图标槽）。
///
/// 保持长按弹出 `NmContextMenu`（重命名 + 删除），防止破坏性删除被左滑误触。
class ConversationList extends StatelessWidget {
  const ConversationList({
    super.key,
    required this.groups,
    required this.onOpen,
    required this.onDelete,
    required this.onRename,
  });

  final List<ConversationGroup> groups;
  final void Function(ConversationItem item) onOpen;
  final void Function(ConversationItem item) onDelete;
  final void Function(ConversationItem item) onRename;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final group in groups) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: NmSpace.xs),
            child: Text(
              group.label,
              style: NmTextStyles.label.copyWith(color: c.inkMuted),
            ),
          ),
          Container(
            margin: const EdgeInsets.only(bottom: NmSpace.md),
            decoration: BoxDecoration(
              color: c.surfaceCard,
              borderRadius: BorderRadius.circular(NmTokens.radiusLg),
              border: Border.all(color: c.borderHairline),
              boxShadow: NmTokens.shadowSubtle,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < group.items.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 64,
                      color: c.divider,
                    ),
                  Builder(
                    builder: (ctx) => _sessionTile(ctx, group.items[i]),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _sessionTile(BuildContext context, ConversationItem item) {
    return GestureDetector(
      onLongPressStart: (details) =>
          _showMenu(context, details.globalPosition, item),
      child: _sessionRow(context, item),
    );
  }

  Future<void> _showMenu(
    BuildContext context,
    Offset position,
    ConversationItem item,
  ) async {
    await NmContextMenu.show(
      context,
      globalPosition: position,
      items: [
        NmMenuItem(
          label: '重命名',
          icon: Icons.edit_outlined,
          onSelected: () => onRename(item),
        ),
        NmMenuItem(
          label: '删除',
          icon: Icons.delete_outline,
          destructive: true,
          onSelected: () => onDelete(item),
        ),
      ],
    );
  }

  Widget _sessionRow(BuildContext context, ConversationItem item) {
    final c = context.nmColors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onOpen(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.brandSoft,
                  border: Border.all(color: c.brandBorder),
                  borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                ),
                child: Icon(
                  Icons.chat_bubble_outline,
                  size: 17,
                  color: c.brand,
                ),
              ),
              const SizedBox(width: NmSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NmTextStyles.cardTitle.copyWith(
                        fontWeight: FontWeight.w500,
                        color: c.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.timeAgo,
                      style: NmTextStyles.caption.copyWith(
                        fontSize: 11.5,
                        color: c.inkMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: NmSpace.xs),
              Icon(Icons.chevron_right, size: 17, color: c.inkPlaceholder),
            ],
          ),
        ),
      ),
    );
  }
}

/// 助理空态（品牌钴蓝光晕 + 主 CTA + 分组白卡快速提问）。
class AssistantEmptyState extends StatelessWidget {
  const AssistantEmptyState({
    super.key,
    required this.onNewChat,
    required this.onQuickPrompt,
  });

  final VoidCallback onNewChat;
  final void Function(String promptId) onQuickPrompt;

  static const _chips =
      <({String id, String label, String desc, IconData icon})>[
    (
      id: 'today_tasks',
      label: '今日紧急待办',
      desc: '梳理群内提到的截止日与重要待办',
      icon: Icons.task_alt_rounded,
    ),
    (
      id: 'today_files',
      label: '最新交付文件',
      desc: '检索今天各群接收的附件与文档',
      icon: Icons.description_outlined,
    ),
    (
      id: 'file_summary',
      label: '核心资料速读',
      desc: '快速提炼巡检、方案或会议要点',
      icon: Icons.auto_awesome,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return Column(
      children: [
        const SizedBox(height: NmSpace.md),
        _halo(c),
        const SizedBox(height: NmSpace.md),
        Text(
          '今天，先处理什么？',
          style: NmTextStyles.pageTitle.copyWith(
            fontSize: 20,
            color: c.inkPrimary,
          ),
        ),
        const SizedBox(height: NmSpace.xxs),
        Text(
          '直接向专属助理提问，自动关联你的群聊与文件上下文',
          textAlign: TextAlign.center,
          style: NmTextStyles.caption.copyWith(color: c.inkMuted),
        ),
        const SizedBox(height: NmSpace.lg),
        NmButton(
          label: '开启新对话',
          onPressed: onNewChat,
          trailing: Icon(Icons.arrow_forward_rounded, size: 17, color: c.inkInverse),
        ),
        const SizedBox(height: NmSpace.xl),
        const NmSectionHeader(title: '快速提问'),
        Container(
          decoration: BoxDecoration(
            color: c.surfaceCard,
            borderRadius: BorderRadius.circular(NmTokens.radiusLg),
            border: Border.all(color: c.borderHairline),
            boxShadow: NmTokens.shadowSubtle,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < _chips.length; i++) ...[
                if (i > 0) Divider(height: 1, indent: 64, color: c.divider),
                NmPressable(
                  soft: true,
                  onTap: () => onQuickPrompt(_chips[i].id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: c.brandSoft,
                            borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                          ),
                          child: Icon(_chips[i].icon, size: 18, color: c.brand),
                        ),
                        const SizedBox(width: NmSpace.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _chips[i].label,
                                style: NmTextStyles.bodyStrong.copyWith(
                                  color: c.inkPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _chips[i].desc,
                                style: NmTextStyles.caption.copyWith(
                                  color: c.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 16,
                          color: c.inkPlaceholder,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _halo(NmColors c) {
    return SizedBox(
      width: 88,
      height: 88,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.brandSoft.withValues(alpha: 0.6),
            ),
          ),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.brandSoft,
              border: Border.all(color: c.brandBorder),
            ),
          ),
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.brand,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.auto_awesome,
              size: 22,
              color: c.inkInverse,
            ),
          ),
        ],
      ),
    );
  }
}

/// 快速提问 id → 实际发问内容。
const Map<String, String> kQuickPromptQuestions = {
  'today_tasks': '今天收到了哪些重要任务？请按紧急程度帮我梳理。',
  'today_files': '今天新收到的文件都是什么？请列出发送群与文件主题。',
  'file_summary': '最近收到的资料有哪些重点内容？请标注来源。',
};

/// 会话标题生成。
String generateConversationTitle(String question) {
  if (question.contains('任务') || question.contains('先做')) return '今天任务优先级梳理';
  if (question.contains('文件') || question.contains('资料')) return '最近文件重点汇总';
  if (question.contains('巡检') || question.contains('异常')) return '巡检记录风险解读';
  return question.length > 16 ? '${question.substring(0, 16)}...' : question;
}
