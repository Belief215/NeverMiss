part of 'assistant_page.dart';

extension _AssistantPageSections on _AssistantPageState {
  /// 底部悬浮入口（收敛为单一清爽胶囊，移除与当前列表重复的「历史」钮和重复「新建」钮）。
  Widget _floatingComposer() {
    final c = context.nmColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, NmSpace.sm),
      child: NmPressable(
        soft: true,
        onTap: () => _openChat(),
        child: Container(
          height: 52,
          padding: const EdgeInsets.fromLTRB(NmSpace.md, 0, 8, 0),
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
              Expanded(
                child: Text(
                  '问点什么…',
                  style: NmTextStyles.body.copyWith(
                    color: c.inkPlaceholder,
                  ),
                ),
              ),
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.brand,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.arrow_upward_rounded,
                  size: 18,
                  color: c.inkInverse,
                ),
              ),
            ],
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
  final Future<bool> Function(ConversationItem item) onDelete;
  final Future<String?> Function(ConversationItem item) onRename;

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
                    physics: NmScrollPhysics.sheet,
                    padding: const EdgeInsets.all(NmSpace.md),
                    children: [
                      ConversationList(
                        groups: groupConversations(_items),
                        onOpen: widget.onOpen,
                        onDelete: (item) async {
                          final deleted = await widget.onDelete(item);
                          if (deleted && mounted) {
                            setState(() {
                              _items = _items
                                  .where((s) => s.id != item.id)
                                  .toList();
                            });
                          }
                        },
                        onRename: (item) async {
                          final newTitle = await widget.onRename(item);
                          if (newTitle != null && mounted) {
                            setState(() {
                              _items = [
                                for (final s in _items)
                                  if (s.id == item.id)
                                    ConversationItem(
                                      id: s.id,
                                      title: newTitle,
                                      lastMessageAt: s.lastMessageAt,
                                      messageCount: s.messageCount,
                                    )
                                  else
                                    s,
                              ];
                            });
                          }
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
