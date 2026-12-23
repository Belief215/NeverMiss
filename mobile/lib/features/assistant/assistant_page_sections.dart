part of 'assistant_page.dart';

extension _AssistantPageSections on _AssistantPageState {
  /// 底部悬浮入口。借鉴 Notion AI 的形态：
  /// **左侧圆形搜索钮 + 中间胶囊输入提示 + 右侧圆形新建钮**。
  ///
  /// 只在**已有会话**时显示——此前用户必须点开一条旧会话、再从聊天窗里
  /// 新建，无法直接从列表页开启新会话。
  Widget _floatingComposer() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          // 左侧：历史对话（与搜索同一视觉位置，功能对应本页真实能力）。
          _circleButton(
            icon: Icons.history,
            tooltip: '历史对话',
            onTap: () => _showConversationsSheet(context),
          ),
          const SizedBox(width: 10),
          // 中间：胶囊输入区。点击即进入新会话的聊天抽屉。
          Expanded(
            child: NmPressable(
              soft: true,
              onTap: () => _openChat(),
              child: Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: NmTokens.bgCard,
                  borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                  border: Border.all(color: NmTokens.borderSoft),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1A0F172A),
                      offset: Offset(0, 6),
                      blurRadius: 20,
                    ),
                  ],
                ),
                child: const Row(
                  children: [
                    Icon(Icons.auto_awesome, size: 18, color: NmTokens.orange600),
                    SizedBox(width: 10),
                    Text(
                      '问点什么…',
                      style: TextStyle(fontSize: 15, color: NmTokens.textPlaceholder),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // 右侧：新建会话。
          _circleButton(
            icon: Icons.edit_outlined,
            tooltip: '开启新对话',
            onTap: () => _openChat(),
          ),
        ],
      ),
    );
  }

  /// 悬浮栏上的圆形按钮。白色实底 + 细边框 + 卡片阴影，与胶囊同高。
  Widget _circleButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: NmPressable(
        soft: true,
        onTap: onTap,
        child: Container(
          width: 52,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: NmTokens.bgCard,
            shape: BoxShape.circle,
            border: Border.all(color: NmTokens.borderSoft),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A0F172A),
                offset: Offset(0, 6),
                blurRadius: 20,
              ),
            ],
          ),
          child: Icon(icon, size: 22, color: NmTokens.textPrimary),
        ),
      ),
    );
  }

  /// 页头。移动端不加 padding-top（H5 的 16px 是为避开浏览器视口）。
  Widget _header() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.chat_bubble_outline, size: 24, color: NmTokens.orange700),
              const SizedBox(width: 8),
              Text(
                '专属助理',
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
              '任务与资料',
              style: TextStyle(fontSize: 14, color: NmTokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// 「历史对话」抽屉的内容。
///
/// 单独成组件是为了让它在**自己的 State 里维护会话列表**——删除/重命名后
/// 直接 `setState` 刷新，而不依赖外层页面的重建（外层 `setState` 传不进来）。
class _ConversationsSheetBody extends StatefulWidget {
  const _ConversationsSheetBody({
    required this.sessions,
    required this.onOpen,
    required this.onDelete,
    required this.onRename,
  });

  final List<ConversationItem> sessions;
  final void Function(ConversationItem item) onOpen;
  final Future<void> Function(ConversationItem item) onDelete;
  final Future<void> Function(ConversationItem item) onRename;

  @override
  State<_ConversationsSheetBody> createState() => _ConversationsSheetBodyState();
}

class _ConversationsSheetBodyState extends State<_ConversationsSheetBody> {
  late List<ConversationItem> _items = List.of(widget.sessions);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text(
          '历史对话',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: NmTokens.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _items.isEmpty
              ? const Center(
                  child: Text(
                    '暂无历史对话',
                    style: TextStyle(fontSize: 13, color: NmTokens.textMuted),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    ConversationList(
                      groups: groupConversations(_items),
                      onOpen: widget.onOpen,
                      onDelete: (item) async {
                        // 先本地移除——抽屉立即响应；
                        // 页面侧的成功/失败由回调负责，这里只同步显示。
                        setState(() {
                          _items = _items.where((s) => s.id != item.id).toList();
                        });
                        await widget.onDelete(item);
                      },
                      onRename: (item) async {
                        await widget.onRename(item);
                        // 重命名后标题可能已变，从页面重新取一份显示。
                        if (mounted) setState(() {});
                      },
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
