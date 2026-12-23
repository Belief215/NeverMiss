import 'package:flutter/material.dart';

import '../../ui/nm_motion.dart';
import '../../ui/nm_context_menu.dart';
import '../../ui/nm_tokens.dart';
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

  /// 序列化为**后端同名字段**，使缓存内容与接口响应同构——
  /// 这样缓存读回时可直接走 [fromJson]，不必维护第二套解析。
  Map<String, dynamic> toJson() => {
        'conversationId': id,
        'title': title,
        'lastMessageAt': lastMessageAt?.toIso8601String(),
        'messageCount': messageCount,
      };

  /// H5 会话列表按时间倒序展示。
  String get timeAgo => conversationTimeAgo(lastMessageAt);
}

/// 会话分组（今天 / 昨天 / 更早）。对应 H5 `conversationGroups`。
class ConversationGroup {
  const ConversationGroup({required this.label, required this.items});
  final String label;
  final List<ConversationItem> items;
}

/// 按 H5 规则分组：今天 / 昨天 / 更早，空组不出现。
List<ConversationGroup> groupConversations(List<ConversationItem> items) {
  final buckets = <String, List<ConversationItem>>{};
  for (final item in items) {
    buckets.putIfAbsent(conversationGroupLabel(item.lastMessageAt), () => []).add(item);
  }
  // 固定顺序取 H5 的 `order`（不按 Map 插入顺序，避免顺序随数据抖动）。
  return [
    for (final label in kConversationGroupOrder)
      if ((buckets[label] ?? const []).isNotEmpty)
        ConversationGroup(label: label, items: buckets[label]!),
  ];
}

/// 会话列表。对应 H5 `AssistantHub.vue` 的会话区与 `ConversationsSheet.vue`。
///
/// 分组与条目样式对齐 H5：按**时间分组**（今天 / 昨天 / 上周 / 过去 30 天 /
/// 更早），每条显示助手图标 + 标题 + 相对时间。
///
/// **与 H5 的刻意差异（维护者要求）**：H5 用左滑露出「删除」，这里改为
/// **长按弹出上下文菜单**（删除 + 重命名）。
/// 理由：左滑是"只有一项操作"的交互，加到两项就很挤；长按菜单可扩展，
/// 且删除是破坏性操作，放在需要刻意长按的菜单里更不易误触。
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final group in groups) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              group.label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: NmTokens.textMuted,
              ),
            ),
          ),
          for (final item in group.items)
            Builder(builder: (context) => _sessionTile(context, item)),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  /// 会话条目。**长按弹出上下文菜单**（删除 / 重命名）。
  ///
  /// 菜单弹出位置由 `GestureDetector.onLongPressStart` 提供的**触点全局坐标**
  /// 决定，因此菜单会出现在手指按下的地方（并做屏幕边缘自适应）。
  Widget _sessionTile(BuildContext context, ConversationItem item) {
    return GestureDetector(
      onLongPressStart: (details) => _showMenu(context, details.globalPosition, item),
      child: _sessionCard(item),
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

  Widget _sessionCard(ConversationItem item) {
    // H5 `.session-item` 是**扁平条目**（`padding: 14px 16px` + 仅下边框、
    // 白底、无圆角无阴影），不是卡片。此前我做成了圆角卡片，与 H5 不符。
    return Material(
      color: NmTokens.bgCard,
      child: InkWell(
        onTap: () => onOpen(item),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: NmTokens.borderSoft)),
          ),
          child: Row(
            children: [
              // H5 `.session-item-icon`：38×38、柔和品牌底色 + 细边框。
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: NmTokens.orange50,
                  border: Border.all(color: NmTokens.orange100),
                  borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                ),
                child: const Icon(Icons.chat_bubble_outline,
                    size: 18, color: NmTokens.orange600),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: NmTokens.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      item.timeAgo,
                      style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, size: 16, color: NmTokens.gray400),
            ],
          ),
        ),
      ),
    );
  }
}

/// 助理空态。对应 H5 `.empty-state`。
///
/// H5 的结构：**品牌光晕**（同心圆 + 图标）→「今天，先处理什么？」→
/// 「开启新对话」主按钮 →「快速提问」三张卡（图标 + 标签 + 描述 + 箭头）。
class AssistantEmptyState extends StatelessWidget {
  const AssistantEmptyState({
    super.key,
    required this.onNewChat,
    required this.onQuickPrompt,
  });

  final VoidCallback onNewChat;
  final void Function(String promptId) onQuickPrompt;

  /// H5 `quickChips`：三个快速提问入口。
  static const _chips = <({String id, String label, String desc, IconData icon, Color color})>[
    (
      id: 'today_tasks',
      label: '今日紧急待办',
      desc: '梳理群内提到的截止日与重要待办',
      icon: Icons.check_box_outlined,
      color: NmTokens.orange700,
    ),
    (
      id: 'today_files',
      label: '最新交付文件',
      desc: '检索今天各群接收的附件与文档',
      icon: Icons.description_outlined,
      color: NmTokens.blue600,
    ),
    (
      id: 'file_summary',
      label: '核心资料速读',
      desc: '快速提炼巡检、方案或会议要点',
      icon: Icons.auto_awesome,
      color: NmTokens.orange600,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _halo(),
        const SizedBox(height: 16),
        const Text(
          '今天，先处理什么？',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: NmTokens.textPrimary,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: onNewChat,
            style: FilledButton.styleFrom(
              backgroundColor: NmTokens.orange600,
              minimumSize: const Size.fromHeight(NmTokens.touchTarget),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(NmTokens.radiusMd),
              ),
            ),
            child: const Text(
              '开启新对话',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Align(
          alignment: Alignment.centerLeft,
          child: Text(
            '快速提问',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: NmTokens.textMuted,
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (final chip in _chips)
          NmPressable(
            soft: true,
            onTap: () => onQuickPrompt(chip.id),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: NmTokens.borderSoft)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: NmTokens.bgSoft,
                      borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                    ),
                    child: Icon(chip.icon, size: 18, color: chip.color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          chip.label,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: NmTokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          chip.desc,
                          style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 14, color: NmTokens.gray400),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// H5 `.empty-halo`：同心圆品牌光晕。
  Widget _halo() {
    return SizedBox(
      width: 96,
      height: 96,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 外圈
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: NmTokens.orange50.withValues(alpha: 0.5),
            ),
          ),
          // 中圈
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: NmTokens.orange50,
            ),
          ),
          // 内圈（图标底）
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: NmTokens.orange600,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.chat_bubble_outline,
                size: 26, color: NmTokens.textInverse),
          ),
        ],
      ),
    );
  }
}

/// 快速提问 id → 实际发问内容。对应 H5 `quickPromptQuestions`。
const Map<String, String> kQuickPromptQuestions = {
  'today_tasks': '今天收到了哪些重要任务？请按紧急程度帮我梳理。',
  'today_files': '今天新收到的文件都是什么？请列出发送群与文件主题。',
  'file_summary': '最近收到的资料有哪些重点内容？请标注来源。',
};

/// 会话标题生成。对应 H5 `generateConversationTitle`。
String generateConversationTitle(String question) {
  if (question.contains('任务') || question.contains('先做')) return '今天任务优先级梳理';
  if (question.contains('文件') || question.contains('资料')) return '最近文件重点汇总';
  if (question.contains('巡检') || question.contains('异常')) return '巡检记录风险解读';
  return question.length > 16 ? '${question.substring(0, 16)}...' : question;
}
