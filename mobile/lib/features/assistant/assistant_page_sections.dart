part of 'assistant_page.dart';

extension _AssistantPageSections on _AssistantPageState {
  /// 底部悬浮入口（Notion 风格胶囊输入栏，统一品牌钴蓝与 Level 2 浮层阴影）。
  Widget _floatingComposer() {
    final c = context.nmColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, NmSpace.sm),
      child: Row(
        children: [
          _circleButton(
            icon: Icons.history_rounded,
            tooltip: '历史对话',
            onTap: () => _showConversationsSheet(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: NmPressable(
              soft: true,
              onTap: () => _openChat(),
              child: Container(
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: NmSpace.md),
                decoration: BoxDecoration(
                  color: c.surfaceElevated,
                  borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                  border: Border.all(color: c.borderHairline),
                  boxShadow: NmTokens.shadowFloating,
                ),
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome, size: 17, color: c.brand),
                    const SizedBox(width: 10),
                    Text(
                      '问点什么…',
                      style: NmTextStyles.body.copyWith(
                        color: c.inkPlaceholder,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          _circleButton(
            icon: Icons.edit_outlined,
            tooltip: '开启新对话',
            accent: true,
            onTap: () => _openChat(),
          ),
        ],
      ),
    );
  }

  Widget _circleButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool accent = false,
  }) {
    final c = context.nmColors;
    return Tooltip(
      message: tooltip,
      child: NmPressable(
        soft: true,
        onTap: onTap,
        child: Container(
          width: 50,
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: accent ? c.brand : c.surfaceElevated,
            shape: BoxShape.circle,
            border: accent ? null : Border.all(color: c.borderHairline),
            boxShadow: NmTokens.shadowFloating,
          ),
          child: Icon(
            icon,
            size: 20,
            color: accent ? c.inkInverse : c.inkPrimary,
          ),
        ),
      ),
    );
  }

  /// 统一页头（复用 `NmPageHeader`）。
  Widget _header() {
    return const NmPageHeader(
      title: '专属助理',
      subtitle: '任务与资料',
    );
  }
}

/// 「历史对话」抽屉内容：自持列表快照并在删除/重命名后立即刷新。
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
        NmSheetHeader(
          title: '历史对话',
          subtitle: _items.isEmpty ? null : '共 ${_items.length} 条会话',
        ),
        Expanded(
          child: SafeArea(
            top: false,
            child: _items.isEmpty
                ? const NmStateView.empty(
                    icon: Icons.chat_bubble_outline,
                    title: '暂无历史对话',
                    description: '开启一次新对话后，历史记录会自动保存在这里。',
                  )
                : ListView(
                    physics: NmScrollPhysics.bouncing,
                    padding: const EdgeInsets.all(NmSpace.md),
                    children: [
                      ConversationList(
                        groups: groupConversations(_items),
                        onOpen: widget.onOpen,
                        onDelete: (item) async {
                          setState(() {
                            _items =
                                _items.where((s) => s.id != item.id).toList();
                          });
                          await widget.onDelete(item);
                        },
                        onRename: (item) async {
                          await widget.onRename(item);
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}
