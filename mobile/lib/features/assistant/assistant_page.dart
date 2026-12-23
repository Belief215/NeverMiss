import 'package:flutter/material.dart';

import '../../api/assistant_api.dart';
import '../../core/nm_client.dart';
import '../../core/page_cache.dart';
import '../../ui/nm_bottom_sheet.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';
import 'chat_sheet.dart';
import 'conversation_list.dart';

/// 助理页。对应 `frontend/src/components/AssistantHub/AssistantHub.vue`。
///
/// **职责划分**：本页只负责「会话列表 + 空态 + 打开聊天抽屉」；
/// 聊天本身的全部状态与渲染在 [ChatSheet] 里，因为
/// `showModalBottomSheet` 的内容不会随本页的 `setState` 重建——
/// 状态留在这里会导致流式回答不显示（已用测试实测确认）。
class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key, required this.client});

  final NmClient client;

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  late final AssistantApi _api = AssistantApi(widget.client);

  bool _loading = false;
  String _error = '';
  List<ConversationItem> _sessions = const [];

  /// 缓存是否已提供数据。为 true 时列表直接渲染，不再显示"正在加载"。
  bool _fromCache = false;

  @override
  void initState() {
    super.initState();
    // **先用缓存渲染**：切到本页时立即可见上次的会话列表，不再闪一下空白。
    // 随后 `_loadSessions` 在后台刷新并回写缓存。
    _restoreFromCache();
    _loadSessions();
  }

  void _restoreFromCache() {
    final cached = PageCache.read<List<dynamic>>(CacheKeys.assistantSessions);
    if (cached == null || cached.isEmpty) return;
    try {
      _sessions = [
        for (final item in cached.whereType<Map<String, dynamic>>())
          ConversationItem.fromJson(item),
      ];
      _fromCache = true;
      // 不从缓存走 loading 态：数据已在手上，显示加载反而造成闪烁。
      _loading = false;
    } catch (_) {
      // 缓存结构不兼容（版本升级等）时忽略，走正常请求。
      _sessions = const [];
      _fromCache = false;
    }
  }

  Future<void> _loadSessions() async {
    setState(() {
      // 已有缓存数据时不显示加载态——那正是"闪一下"的来源。
      _loading = !_fromCache;
      _error = '';
    });
    try {
      final data = await _api.conversations();
      final rows = data['rows'] ?? data['list'] ?? data['conversations'];
      if (!mounted) return;
      final list = rows is List
          ? rows
              .whereType<Map<String, dynamic>>()
              .map(ConversationItem.fromJson)
              .toList()
          : <ConversationItem>[];
      setState(() {
        _sessions = list;
        _fromCache = list.isNotEmpty;
      });
      // 回写缓存，供下次切换直接使用。
      await PageCache.write(
        CacheKeys.assistantSessions,
        [for (final s in list) s.toJson()],
      );
    } catch (e) {
      if (!mounted) return;
      // 有缓存时不把错误铺满界面——用户手上的数据仍然可用。
      if (!_fromCache) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deleteConversation(ConversationItem item) async {
    try {
      await _api.deleteConversation(item.id);
      if (!mounted) return;
      setState(() => _sessions = _sessions.where((s) => s.id != item.id).toList());
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('删除失败：$e')));
    }
  }

  /// 重命名会话。
  ///
  /// 走 `PUT /api/assistant/conversations/{id}`：**服务端持久化**。
  /// 成功后本地乐观更新列表，省一次列表请求；失败则回滚并提示。
  Future<void> _renameConversation(ConversationItem item) async {
    final controller = TextEditingController(text: item.title);
    final newTitle = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('重命名会话', style: TextStyle(fontSize: 17)),
        content: TextField(
          controller: controller,
          autofocus: true,
          // 与后端 `@Size(max = 32)` / Service 的 TITLE_MAX_LENGTH 一致。
          // 此前写 40，用户输入 33–40 字会被后端拒绝并报错。
          maxLength: 32,
          decoration: const InputDecoration(
            hintText: '输入新的会话名称',
            counterText: '',
          ),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (!mounted || newTitle == null || newTitle.isEmpty) return;
    if (newTitle == item.title) return;

    // 乐观更新：先改本地，界面立即响应。
    final previous = _sessions;
    setState(() {
      _sessions = [
        for (final s in _sessions)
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

    try {
      await _api.renameConversation(item.id, newTitle);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已重命名')),
      );
    } catch (e) {
      // 失败必须回滚，否则界面会显示一个并未保存的标题。
      if (!mounted) return;
      setState(() => _sessions = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('重命名失败：$e')),
      );
    }
  }

  /// 打开聊天抽屉。
  ///
  /// H5 的聊天是**全屏抽屉**（拖拽关闭），不是内嵌面板——这样对话获得完整视口，
  /// 键盘弹起时也不会把消息区压扁。
  Future<void> _openChat({
    String? conversationId,
    String title = '',
    String? prompt,
  }) async {
    // H5 `.chat-sheet { height: 100dvh }`——聊天抽屉**完全占满屏幕**。
    // 键盘避让由 NmBottomSheet 统一处理（showModalBottomSheet 自己不处理，
    // 已实测确认：键盘弹起时内容 y 坐标不变、被遮挡）。
    await NmBottomSheet.show<void>(
      context,
      heightFactor: 1.0,
      barrierColor: const Color(0x4D111827),
      child: ChatSheet(
        client: widget.client,
        initialConversationId: conversationId,
        initialTitle: title,
        initialPrompt: prompt,
        onSessionsChanged: _loadSessions,
        onOpenHistory: (ctx) => _showConversationsSheet(ctx),
      ),
    );

    // **抽屉关闭后刷新列表**。
    //
    // `show` 是 await 的，此处即"抽屉已关闭"。用户可能新建了会话、
    // 或聊了几轮——列表必须反映出来，否则要切走再切回才看到新会话。
    // 放在这里而不是只依赖 `onSessionsChanged`：后者只在流式结束的
    // finally 里触发，中途关闭、只发一句就退出等路径都会漏掉。
    if (mounted) await _loadSessions();
  }

  /// 会话列表抽屉。对应 H5 `ConversationsSheet.vue`。
  ///
  /// **内容必须是自持状态的组件**：`showModalBottomSheet` 的内容不会随调用方
  /// 的 `setState` 重建（聊天抽屉踩过同一个坑）。若这里只用一个 `Builder`，
  /// 在抽屉内删除会话后，外层 `_sessions` 虽然变了，**抽屉里却仍显示旧列表**
  /// ——表现为"删除不实时更新"。
  Future<void> _showConversationsSheet(BuildContext sheetContext) async {
    await NmBottomSheet.show<void>(
      context,
      heightFactor: 0.88,
      child: _ConversationsSheetBody(
        // 传入当前快照；抽屉内部的删除/重命名会回调并自行刷新显示。
        sessions: _sessions,
        onOpen: (item) {
          Navigator.of(context).pop();
          _openChat(conversationId: item.id, title: item.title);
        },
        onDelete: _deleteConversation,
        onRename: _renameConversation,
      ),
    );
    // 关闭后同步一次，使列表页与抽屉内保持一致。
    if (mounted) await _loadSessions();
  }

  @override
  Widget build(BuildContext context) {
    final hasSessions = _sessions.isNotEmpty;

    // 悬浮底栏与页面主体叠放：**只有存在会话时才显示**。
    // 空态本身已经有「开启新对话」主按钮，再加一个入口是重复的。
    return NmPage(
      scrollable: false,
      child: Stack(
        children: [
          Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          if (_loading && !hasSessions)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                '正在加载对话…',
                style: TextStyle(fontSize: 12, color: NmTokens.textMuted),
              ),
            )
          else if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _error,
                      style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                    ),
                  ),
                  IconButton(
                    onPressed: _loadSessions,
                    icon: const Icon(Icons.refresh, size: 18),
                    tooltip: '重新加载对话',
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  ),
                ],
              ),
            ),
          Expanded(
            child: hasSessions
                ? ListView(
                    // 底部留出悬浮栏的高度，避免最后一条会话被它盖住。
                    padding: const EdgeInsets.only(bottom: 96),
                    children: [
                      ConversationList(
                        groups: groupConversations(_sessions),
                        onOpen: (item) =>
                            _openChat(conversationId: item.id, title: item.title),
                        onDelete: _deleteConversation,
                        onRename: _renameConversation,
                      ),
                    ],
                  )
                : SingleChildScrollView(
                    child: AssistantEmptyState(
                      onNewChat: _openChat,
                      onQuickPrompt: (promptId) {
                        final question = kQuickPromptQuestions[promptId];
                        if (question != null) _openChat(prompt: question);
                      },
                    ),
                  ),
          ),
          ],
          ),
          if (hasSessions)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _floatingComposer(),
            ),
        ],
      ),
    );
  }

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
