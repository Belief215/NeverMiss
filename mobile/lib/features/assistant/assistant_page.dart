import 'package:flutter/material.dart';

import '../../api/assistant_api.dart';
import '../../core/nm_client.dart';
import '../../core/page_cache.dart';
import '../../ui/nm_bottom_sheet.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';
import 'chat_sheet.dart';
import 'conversation_list.dart';

part 'assistant_page_sections.dart';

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

  Future<bool> _deleteConversation(ConversationItem item) async {
    final c = context.nmColors;
    final confirmed = await NmDialog.show<bool>(
      context,
      title: '删除该对话？',
      subtitle: '「${item.title}」删除后云端记录将无法恢复。',
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(
            foregroundColor: c.inkSecondary,
            minimumSize: const Size(64, NmTokens.touchTarget),
          ),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: c.danger,
            foregroundColor: c.inkInverse,
            minimumSize: const Size(76, NmTokens.touchTarget),
          ),
          child: const Text('删除'),
        ),
      ],
    );
    if (confirmed != true || !mounted) return false;

    try {
      await _api.deleteConversation(item.id);
      if (!mounted) return true;
      final remaining = _sessions.where((s) => s.id != item.id).toList();
      setState(() => _sessions = remaining);
      await PageCache.write(
        CacheKeys.assistantSessions,
        [for (final s in remaining) s.toJson()],
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('删除失败：$e')));
      return false;
    }
  }

  /// 重命名会话。
  ///
  /// 走 `PUT /api/assistant/conversations/{id}`：**服务端持久化**。
  /// 成功后本地乐观更新列表，省一次列表请求；失败则回滚并提示。
  /// 返回持久化后的新标题；取消或失败返回 null（供抽屉同步刷新）。
  Future<String?> _renameConversation(ConversationItem item) async {
    final newTitle = await NmDialog.prompt(
      context,
      title: '重命名会话',
      initialValue: item.title,
      hintText: '输入新的会话名称',
      // 与后端 `@Size(max = 32)` / Service 的 TITLE_MAX_LENGTH 一致。
      maxLength: 32,
      cancelLabel: '取消',
      confirmLabel: '保存',
    );

    if (!mounted || newTitle == null || newTitle.isEmpty) return null;
    if (newTitle == item.title) return null;

    // 乐观更新：先改本地，界面立即响应。
    final previous = _sessions;
    final updated = [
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
    setState(() => _sessions = updated);

    try {
      await _api.renameConversation(item.id, newTitle);
      if (!mounted) return newTitle;
      await PageCache.write(
        CacheKeys.assistantSessions,
        [for (final s in updated) s.toJson()],
      );
      if (!mounted) return newTitle;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已重命名')),
      );
      return newTitle;
    } catch (e) {
      // 失败必须回滚，否则界面会显示一个并未保存的标题。
      if (!mounted) return null;
      setState(() => _sessions = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('重命名失败：$e')),
      );
      return null;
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
      heightFactor: 0.85,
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
                const Expanded(
                  child: NmStateView.loading(title: '正在加载对话…'),
                )
              else if (_error.isNotEmpty && !hasSessions)
                Expanded(
                  child: NmStateView.error(
                    title: '对话列表暂时无法加载',
                    description: _error,
                    onRetry: _loadSessions,
                    retryLabel: '重新加载',
                  ),
                )
              else
                Expanded(
                  child: hasSessions
                      ? NmRefreshIndicator(
                          onRefresh: _loadSessions,
                          child: ListView(
                            physics: NmScrollPhysics.bouncingAlwaysScrollable,
                            padding: const EdgeInsets.only(bottom: 96),
                            children: [
                              if (_error.isNotEmpty) ...[
                                NmNotice(
                                  tone: NmNoticeTone.error,
                                  child: Text(_error),
                                ),
                                const SizedBox(height: NmSpace.sm),
                              ],
                              ConversationList(
                                groups: groupConversations(_sessions),
                                onOpen: (item) => _openChat(
                                  conversationId: item.id,
                                  title: item.title,
                                ),
                                onDelete: _deleteConversation,
                                onRename: _renameConversation,
                              ),
                            ],
                          ),
                        )
                      : NmRefreshIndicator(
                          onRefresh: _loadSessions,
                          child: SingleChildScrollView(
                            physics: NmScrollPhysics.bouncingAlwaysScrollable,
                            padding: const EdgeInsets.only(bottom: NmSpace.xxl),
                            child: AssistantEmptyState(
                              onNewChat: _openChat,
                              onQuickPrompt: (promptId) {
                                final question = kQuickPromptQuestions[promptId];
                                if (question != null) {
                                  _openChat(prompt: question);
                                }
                              },
                            ),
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
}
