import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';

import '../../api/assistant_api.dart';
import '../../api/document_api.dart';
import '../../core/auth_store.dart';
import '../../core/download_policy.dart';
import '../../core/download_service.dart';
import '../../core/nm_client.dart';
import '../../core/nm_exception.dart';
import '../../core/preferences_store.dart';
import '../../models/nm_models.dart';
import '../../core/sse.dart'
    show TextDelta, ThinkingDelta, ToolCallEvent, DocumentProposalEvent, DoneEvent, ErrorEvent;
import '../../ui/nm_state.dart';
import '../../ui/nm_tokens.dart';
import 'chat_models.dart';
import 'chat_turn_view.dart';
import 'conversation_list.dart';
import 'reference_file_picker.dart';

/// 聊天抽屉的内容。对应 H5 `ChatSheet.vue` 及其子组件。
///
/// **为什么聊天状态由本组件自己持有，而不是放在页面里**：
/// `showModalBottomSheet` 的内容**不会随调用方的 `setState` 重建**（已用测试
/// 实测确认）。如果状态留在页面里，流式增量只会更新页面、抽屉里永远停在最初
/// 那一帧——表现为"回答不出现"。因此状态必须与抽屉同生命周期。
///
/// 这里也**不使用 `StatefulBuilder`**：它的 `setSheetState` 只在抽屉自己的
/// builder 闭包内可见，无法从异步流式回调里驱动。本组件自己就是 StatefulWidget，
/// 异步回调直接调用自己的 `setState` 即可。
///
/// 与 H5 一致的关键行为：
/// - 终止事件（done/error）之后不再消费后续增量；
/// - 连接在终止事件后被提前关闭**不算失败**（服务端分块收尾是正常的），
///   否则会把已完整的回答当成错误、回退并重复渲染一遍；
/// - 失败时**丢弃半截流产物**再降级到非流式，避免工具行与正文重复出现。
/// 文档提案的动作 → 界面文案。
///
/// 抽成纯函数是为了可测：三种动作对用户是三件不同的事，
/// 统一显示"生成文档"会让人不知道点下去会发生什么——尤其从零创建
/// **没有参考文件**，说成"按文件生成"会让人以为选错了文件。
///
/// 返回 (副标题, 确认按钮文案)。
(String, String) proposalActionLabels(String action) {
  switch (action) {
    case 'convert_document':
      return ('格式转换', '确认转换');
    case 'create_document':
      return ('新建文档', '确认新建');
    default:
      return ('生成文档', '确认生成');
  }
}

class ChatSheet extends StatefulWidget {
  const ChatSheet({
    super.key,
    required this.client,
    this.initialConversationId,
    this.initialTitle = '',
    this.initialPrompt,
    this.onOpenHistory,
    this.onSessionsChanged,
  });

  final NmClient client;

  /// 打开时若带会话 id，则自动加载该会话的历史消息。
  final String? initialConversationId;
  final String initialTitle;

  /// 打开后自动发送的首个提问（快速提问入口用）。
  final String? initialPrompt;

  /// 打开历史会话列表（由页面负责，避免会话逻辑在两处重复）。
  final void Function(BuildContext sheetContext)? onOpenHistory;

  /// 一轮对话结束后通知页面刷新会话列表（标题/时间可能变化）。
  final VoidCallback? onSessionsChanged;

  @override
  State<ChatSheet> createState() => _ChatSheetState();
}

class _ChatSheetState extends State<ChatSheet> {
  late final AssistantApi _api = AssistantApi(widget.client);

  final _controller = TextEditingController();
  final _scrollController = ScrollController();

  final List<ChatMessage> _messages = [];
  final List<ToolCallMessage> _tools = [];
  final List<Map<String, dynamic>> _proposals = [];

  String? _conversationId;
  String _title = '';
  bool _streaming = false;
  bool _loadingHistory = false;

  /// 用户显式选择的参考文件。模型无法指定文件——只能由这里下发。
  final List<FileInfo> _referenceFiles = [];
  CancelToken? _cancelToken;

  /// 打字机定时器：降级路径逐字渲染用。对应 H5 的 `schedule`。
  Timer? _typewriterTimer;

  /// 编排 token。切换会话/停止/新建时自增，使在途回调失效——
  /// 对应 H5 的 `orchestrationToken`，防止上一轮迟到的事件写进新会话。
  int _orchestration = 0;

  /// 本轮是否已达终止态。终止后迟到的传输错误不得触发降级。
  bool _settled = false;

  /// 「已复制」提示的回合 key（1.6 秒后清除）。
  String? _copiedTurnKey;

  /// 已展开来源的回合 key 集合。
  ///
  /// **必须由本组件持有并 setState**：之前放在回合组件里用静态 Set，
  /// 改了集合却不触发重建，表现为"展开来源点不开"。
  final Set<String> _expandedSourceKeys = {};

  /// 是否跟随最新内容。对应 H5 `following`。
  ///
  /// **必须由"用户意图"驱动，而不是单纯的距离判断**：只要用户在滑动，
  /// 就立刻停止跟随——否则流式输出的每一次增量都会把视口拽回底部，
  /// 用户根本滑不动（这是真实的体验缺陷）。
  bool _following = true;

  /// 最近一次滚动方向：>0 向下（朝最新），<0 向上，0 静止。
  /// 对应 H5 的 `direction`。只有**向下滑且接近底部**才恢复跟随。
  int _scrollDirection = 0;

  /// 跟随滚动的节流计时器。对应 H5 `scheduleFollow` 的 50ms 去抖——
  /// 流式增量可能每几十毫秒一次，每次都滚会抖动且抢走滚动权。
  Timer? _followTimer;


  /// 提案执行中：禁用按钮、避免重复提交。
  bool _generating = false;

  /// 正在下载文件。用于把下载按钮切成进度态——此前点「下载」瞬间关抽屉，
  /// 用户既看不到进度，也不知道是否真的成功了。
  bool _downloading = false;

  /// 文件落盘服务。默认写入应用专属目录（无需存储权限）。
  final DownloadService _downloadService = DownloadService();

  /// 流式时思考链是否默认展开（本机偏好，按账号隔离）。
  bool _expandThinking = false;

  int _seed = 0;

  @override
  void initState() {
    super.initState();
    _conversationId = widget.initialConversationId ??
        // 新建会话也要有 ID，否则后端无法建档（见 newConversationId 的说明）。
        newConversationId();
    _title = widget.initialTitle;
    _scrollController.addListener(_onScroll);
    _loadThinkingPreference();
    // 只有「打开已有会话」才加载历史；新建会话即使已有 ID 也没有记录。
    if (widget.initialConversationId != null) {
      _loadHistory();
    } else {
      final prompt = widget.initialPrompt;
      if (prompt != null && prompt.isNotEmpty) {
        // 等首帧完成再发送，确保滚动控制器已挂载。
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _send(prompt);
        });
      }
    }
  }

  @override
  void dispose() {
    _clearOrchestration();
    _followTimer?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadThinkingPreference() async {
    final accountId = await AuthStore.instance.accountId();
    final prefs = await PreferencesStore.read(accountId);
    if (!mounted) return;
    setState(() => _expandThinking = prefs['expandThinkingWhileStreaming'] ?? false);
  }

  void _clearOrchestration() {
    _orchestration += 1;
    _cancelToken?.cancel();
    _cancelToken = null;
    _typewriterTimer?.cancel();
    _typewriterTimer = null;
    _streaming = false;
  }

  String _nextId(String prefix) => '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_seed++}';

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    // H5 用 64px 作为"接近底部"的判定。
    final remaining = pos.maxScrollExtent - pos.pixels;
    // 只有**向下滑动且接近底部**才恢复跟随——单纯"离底部近"不够，
    // 否则用户往上轻推一下就会被拽回去。
    if (remaining < 64 && _scrollDirection > 0 && !_following) {
      setState(() => _following = true);
    } else if (remaining >= 64 && _following) {
      setState(() => _following = false);
    }
  }

  /// 用户开始触摸列表 → 立即停止跟随。对应 H5 `onTouchStart`。
  void _onUserScrollStart() {
    if (_following) setState(() => _following = false);
    _scrollDirection = 0;
  }

  void _jumpToLatest() {
    setState(() {
      _following = true;
      _scrollDirection = 0;
    });
    _scheduleFollow();
  }

  /// 请求滚到底部（节流 50ms）。对应 H5 `scheduleFollow`。
  ///
  /// 节流有两个作用：避免流式高频增量导致的抖动；给用户留出滚动机会——
  /// 期间只要用户一触摸，[_following] 就变 false，定时器不会再抢回视口。
  void _scheduleFollow() {
    if (!mounted || !_following || _followTimer != null) return;
    _followTimer = Timer(const Duration(milliseconds: 50), () {
      _followTimer = null;
      if (!mounted || !_following) return;
      _scrollToBottom();
    });
  }

  void _scrollToBottom() {
    if (!_following) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      // 用 jumpTo 而非 animateTo：流式每 50ms 一次，动画会互相打断。
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  // ---------- 历史加载 ----------

  Future<void> _loadHistory() async {
    final id = _conversationId;
    if (id == null) return;
    final token = _orchestration;
    setState(() {
      _expandedSourceKeys.clear();
      _loadingHistory = true;
      _messages.clear();
      _tools.clear();
      _proposals.clear();
    });

    try {
      final raw = await _api.messages(id);
      if (!mounted || token != _orchestration) return;
      setState(() => _messages.addAll(_restoreMessages(raw)));
      _scrollToBottom();
    } catch (e) {
      if (!mounted || token != _orchestration) return;
      setState(() => _messages
          .add(ErrorMessage(id: _nextId('err'), errorText: '会话加载失败：$e')));
    } finally {
      if (mounted && token == _orchestration) {
        setState(() => _loadingHistory = false);
      }
    }
  }

  /// 把历史消息还原成消息对象。对应 H5 `openConversation` 的 `flatMap`。
  ///
  /// 要点：**历史恢复的思考链始终折叠**（H5 `createRestoredThinkingMessage`
  /// 固定 `collapsed: true`），不受"流式时默认展开"偏好影响——已完成的
  /// 思考过程不该抢占屏幕。
  List<ChatMessage> _restoreMessages(List<dynamic> raw) {
    final result = <ChatMessage>[];
    for (final item in raw) {
      if (item is! Map<String, dynamic>) continue;
      final role = '${item['role'] ?? 'assistant'}';
      final content = '${item['content'] ?? ''}';

      if (role == 'user') {
        final refs = item['referenceFiles'];
        result.add(UserMessage(
          id: _nextId('user'),
          content: content,
          references:
              refs is List ? refs.whereType<Map<String, dynamic>>().toList() : const [],
        ));
        continue;
      }

      final reasoning = '${item['reasoning'] ?? ''}';
      if (reasoning.isNotEmpty) {
        result.add(ThinkingMessage(
          id: _nextId('think'),
          thinkingText: reasoning,
          status: ChatStatus.done,
          durationMs:
              item['thinkingDurationMs'] is int ? item['thinkingDurationMs'] as int : 0,
          collapsed: true,
        ));
      }

      final citationsRaw = item['citations'];
      result.add(AssistantTextMessage(
        id: _nextId('ai'),
        content: content,
        status: ChatStatus.done,
        citations: citationsRaw is List
            ? citationsRaw.whereType<Map<String, dynamic>>().toList()
            : const [],
      ));
    }
    return result;
  }

  // ---------- 发送与流式 ----------

  void _send(String text) {
    final content = text.trim();
    if (content.isEmpty || _streaming) return;
    // **发送后收起键盘**：用户已表达完意图，键盘继续占着半屏只会压缩
    // 回答的可视区域（H5 同样在发送时收起）。
    FocusScope.of(context).unfocus();
    _controller.clear();
    setState(() {
      if (_title.isEmpty) _title = generateConversationTitle(content);
    });
    _runConversation(content);
  }

  void _startNew() {
    _clearOrchestration();
    setState(() {
      _expandedSourceKeys.clear();
      // **必须先生成会话 ID**：后端的 `recordExchange` 依赖请求里的
      // conversationId 来创建会话记录。若不传，会话永远不会出现在历史列表里
      // ——这正是"手机创建的会话看不到、H5 创建的却能看到"的原因
      // （H5 在新建时就生成 `session-${Date.now()}` 并始终随请求下发）。
      _conversationId = newConversationId();
      _messages.clear();
      _tools.clear();
      _proposals.clear();
      _referenceFiles.clear();
      _controller.clear();
      _title = '';
      _streaming = false;
    });
  }

  Future<void> _runConversation(String question) async {
    final token = ++_orchestration;
    _settled = false;

    final thinking = ThinkingMessage(
      id: _nextId('think'),
      thinkingText: '',
      status: ChatStatus.streaming,
      // 新回复的初始展开态由偏好决定（设置页可关）。
      collapsed: !_expandThinking,
    );
    setState(() {
      _messages.add(UserMessage(id: _nextId('user'), content: question));
      _messages.add(thinking);
      _streaming = true;
    });
    _scrollToBottom();

    AssistantTextMessage? textMessage;
    AssistantTextMessage ensureText() {
      final existing = textMessage;
      if (existing != null) return existing;
      final created = AssistantTextMessage(
        id: _nextId('ai'),
        content: '',
        status: ChatStatus.streaming,
        streaming: true,
      );
      textMessage = created;
      setState(() => _messages.add(created));
      return created;
    }

    /// 回答开始生成 → 折叠思考（用户手动操作过则尊重用户）。
    void collapseThinking() {
      final index = _messages.indexWhere((m) => m.id == thinking.id);
      if (index == -1) return;
      final current = _messages[index] as ThinkingMessage;
      if (current.userToggled) return;
      setState(() => _messages[index] = current.copyWithThinking(collapsed: true));
    }

    void patch(String id, ChatMessage Function(ChatMessage old) update) {
      final index = _messages.indexWhere((m) => m.id == id);
      if (index == -1) return;
      setState(() => _messages[index] = update(_messages[index]));
    }

    // H5：只带最近 20 条上下文，避免请求体无限增长。
    final payload = <String, dynamic>{
      // 始终下发：后端以此建立/更新会话记录。H5 同样始终发送
      // （`conversationId: activeSessionId.value`）。
      if (_conversationId != null) 'conversationId': _conversationId,
      if (_referenceFiles.isNotEmpty)
        'referenceFileIds': [for (final f in _referenceFiles) f.id],
      'messages': [
        for (final m in _messages.whereType<UserMessage>())
          {'role': 'user', 'content': m.content},
      ].take(20).toList(),
    };

    _cancelToken = CancelToken();
    var sawTerminal = false;

    try {
      await for (final event in _api.streamChat(payload, cancelToken: _cancelToken)) {
        if (!mounted || token != _orchestration) return;
        switch (event) {
          case ThinkingDelta(:final text):
            patch(thinking.id, (old) {
              final t = old as ThinkingMessage;
              return t.copyWithThinking(thinkingText: '${t.thinkingText}$text');
            });
          case TextDelta(:final content):
            collapseThinking();
            final target = ensureText();
            patch(target.id, (old) {
              final t = old as AssistantTextMessage;
              return t.copyWithText(
                content: '${t.content}$content',
                streaming: true,
                status: ChatStatus.streaming,
              );
            });
          case ToolCallEvent(:final data):
            collapseThinking();
            setState(() => _tools.add(ToolCallMessage(
                  id: _nextId('tool'),
                  toolName: '${data['tool'] ?? 'tool'}',
                  label: '${data['label'] ?? '查询'}',
                  toolStatus: _toolStatusOf('${data['status'] ?? 'success'}'),
                  summary: '${data['summary'] ?? ''}',
                  status:
                      data['status'] == 'failed' ? ChatStatus.failed : ChatStatus.done,
                )));
          case DocumentProposalEvent(:final data):
            // 提案只是数据，服务端尚未生成文件——需用户确认后才执行。
            setState(() => _proposals.add(data));
          case DoneEvent(:final data):
            sawTerminal = true;
            _settled = true;
            final id = data['conversationId'];
            if (id != null) _conversationId = '$id';
            // 终止事件里的正文是权威版本，覆盖流式拼接结果。
            final target = ensureText();
            final citations = data['citations'];
            patch(target.id, (old) {
              final t = old as AssistantTextMessage;
              return t.copyWithText(
                content: '${data['text'] ?? t.content}',
                streaming: false,
                status: ChatStatus.done,
                citations: citations is List
                    ? citations.whereType<Map<String, dynamic>>().toList()
                    : t.citations,
              );
            });
            _finalizeThinking(thinking.id, data);
          case ErrorEvent(:final message):
            sawTerminal = true;
            _settled = true;
            _failTurn(thinking.id, message);
        }
        _scrollToBottom();
      }
    } on DioException catch (e) {
      if (!mounted || token != _orchestration) return;
      if (!_settled) {
        await _fallbackBuffered(
          payload,
          token,
          thinking.id,
          e.type == DioExceptionType.cancel ? '已停止生成' : '连接中断，请重试',
        );
      }
    } on NmException catch (e) {
      if (mounted && token == _orchestration && !_settled) {
        await _fallbackBuffered(payload, token, thinking.id, e.message);
      }
    } catch (_) {
      if (mounted && token == _orchestration && !_settled) {
        await _fallbackBuffered(payload, token, thinking.id, '连接中断，请重试');
      }
    } finally {
      if (mounted && token == _orchestration) {
        setState(() {
          _streaming = false;
          // 兜底：仍在流式状态的消息标记完成，避免界面停在半截。
          for (var i = 0; i < _messages.length; i++) {
            final m = _messages[i];
            if (m.status == ChatStatus.streaming && m is! ThinkingMessage) {
              _messages[i] = m.copyWith(status: ChatStatus.done);
            }
          }
        });
        if (!sawTerminal && !_settled) {
          final target = ensureText();
          patch(target.id, (old) => old.copyWith(status: ChatStatus.done));
        }
        widget.onSessionsChanged?.call();
      }
    }
  }

  static ToolStatus _toolStatusOf(String raw) {
    switch (raw) {
      case 'failed':
        return ToolStatus.failed;
      case 'running':
        return ToolStatus.running;
      default:
        return ToolStatus.success;
    }
  }

  /// 终止时定稿思考块。对应 H5 `onDone`：
  /// **有真实思考内容才保留**，否则删除占位而不是编造一段。
  void _finalizeThinking(String thinkingId, Map<String, dynamic> data) {
    final index = _messages.indexWhere((m) => m.id == thinkingId);
    if (index == -1) return;
    final current = _messages[index] as ThinkingMessage;
    final reasoning = '${data['reasoning'] ?? current.thinkingText}';
    if (reasoning.isEmpty) {
      setState(() => _messages.removeAt(index));
      return;
    }
    setState(() => _messages[index] = current.copyWithThinking(
          status: ChatStatus.done,
          thinkingText: reasoning,
          durationMs:
              data['thinkingDurationMs'] is int ? data['thinkingDurationMs'] as int : 0,
          collapsed: current.userToggled ? current.collapsed : true,
        ));
  }

  void _failTurn(String thinkingId, String message) {
    final index = _messages.indexWhere((m) => m.id == thinkingId);
    setState(() {
      if (index != -1) _messages.removeAt(index);
      _messages.add(ErrorMessage(id: _nextId('err'), errorText: message));
    });
  }

  /// 降级路径：丢弃半截流产物后走非流式接口，用打字机逐字呈现。
  ///
  /// **必须先丢弃**：否则降级渲染会把工具行与正文再追加一遍，界面上出现重复。
  Future<void> _fallbackBuffered(
    Map<String, dynamic> payload,
    int token,
    String thinkingId,
    String reason,
  ) async {
    final thinkingIndex = _messages.indexWhere((m) => m.id == thinkingId);
    setState(() {
      if (thinkingIndex != -1) {
        final keep = <ChatMessage>[
          ..._messages.take(thinkingIndex + 1),
          ..._messages.skip(thinkingIndex + 1).whereType<UserMessage>(),
        ];
        _messages
          ..clear()
          ..addAll(keep);
        _messages[thinkingIndex] =
            (_messages[thinkingIndex] as ThinkingMessage).copyWithThinking(
          status: ChatStatus.streaming,
          thinkingText: '',
        );
      }
      _tools.clear();
    });

    try {
      final response = await _api.chat(payload);
      if (!mounted || token != _orchestration) return;
      await _renderBuffered(response, token);
    } catch (_) {
      if (!mounted || token != _orchestration) return;
      _failTurn(thinkingId, reason);
    }
  }

  /// 把非流式响应按流式同样的消息形态渲染（H5 约束 T1：两条路径驱动同一套 UI）。
  Future<void> _renderBuffered(Map<String, dynamic> data, int token) async {
    final events = data['events'];
    if (events is List) {
      for (final raw in events) {
        if (!mounted || token != _orchestration) return;
        if (raw is! Map<String, dynamic>) continue;
        final type = '${raw['type'] ?? ''}';
        if (type == 'document_proposal') {
          setState(() => _proposals.add(raw));
        } else if (type == 'tool_call') {
          setState(() => _tools.add(ToolCallMessage(
                id: _nextId('tool'),
                toolName: '${raw['tool'] ?? 'tool'}',
                label: '${raw['label'] ?? '查询'}',
                toolStatus: _toolStatusOf('${raw['status'] ?? 'success'}'),
                summary: '${raw['summary'] ?? ''}',
                status:
                    raw['status'] == 'failed' ? ChatStatus.failed : ChatStatus.done,
              )));
        } else if (type == 'text') {
          await _typewriter('${raw['content'] ?? ''}', token);
        }
      }
    }

    final text = '${data['text'] ?? ''}';
    if (text.isNotEmpty && !_messages.any((m) => m is AssistantTextMessage)) {
      await _typewriter(text, token);
    }
    final reasoning = '${data['reasoning'] ?? ''}';
    if (reasoning.isNotEmpty) {
      final thinking = _messages.whereType<ThinkingMessage>().lastOrNull;
      if (thinking != null) {
        final index = _messages.indexOf(thinking);
        setState(() => _messages[index] = thinking.copyWithThinking(
              status: ChatStatus.done,
              thinkingText: reasoning,
              durationMs: data['thinkingDurationMs'] is int
                  ? data['thinkingDurationMs'] as int
                  : 0,
              collapsed: thinking.userToggled ? thinking.collapsed : true,
            ));
      }
    }
  }

  /// 打字机：把一段文本逐段呈现。H5 每 **24ms** 追加 **4 个字符**。
  ///
  /// 这不是装饰——非流式接口一次性返回全文，逐字呈现让用户能感知进度，
  /// 也让两条路径的观感一致。
  Future<void> _typewriter(String fullText, int token) async {
    final message = AssistantTextMessage(
      id: _nextId('ai'),
      content: '',
      status: ChatStatus.streaming,
      streaming: true,
    );
    setState(() => _messages.add(message));

    const chunk = 4;
    var cursor = 0;
    final completer = Completer<void>();
    void tick() {
      if (!mounted || token != _orchestration) {
        if (!completer.isCompleted) completer.complete();
        return;
      }
      cursor = (cursor + chunk).clamp(0, fullText.length);
      final finished = cursor >= fullText.length;
      final index = _messages.indexWhere((m) => m.id == message.id);
      if (index != -1) {
        setState(() => _messages[index] = message.copyWithText(
              content: fullText.substring(0, cursor),
              streaming: !finished,
              status: finished ? ChatStatus.done : ChatStatus.streaming,
            ));
      }
      _scrollToBottom();
      if (finished) {
        if (!completer.isCompleted) completer.complete();
      } else {
        _typewriterTimer = Timer(const Duration(milliseconds: 24), tick);
      }
    }

    _typewriterTimer = Timer(const Duration(milliseconds: 40), tick);
    await completer.future;
  }

  void _stop() {
    _clearOrchestration();
    setState(() {
      for (var i = 0; i < _messages.length; i++) {
        final m = _messages[i];
        if (m.status != ChatStatus.streaming) continue;
        _messages[i] = switch (m) {
          ThinkingMessage() => m.copyWithThinking(status: ChatStatus.done),
          AssistantTextMessage() => m.copyWithText(streaming: false, status: ChatStatus.done),
          _ => m.copyWith(status: ChatStatus.done),
        };
      }
      for (var i = 0; i < _tools.length; i++) {
        if (_tools[i].toolStatus == ToolStatus.running) {
          _tools[i] = ToolCallMessage(
            id: _tools[i].id,
            toolName: _tools[i].toolName,
            label: _tools[i].label,
            toolStatus: ToolStatus.failed,
            summary: '已停止',
            status: ChatStatus.failed,
          );
        }
      }
    });
  }

  /// 重试：从错误消息位置重发上一条用户提问。
  void _retry(ErrorMessage error) {
    final index = _messages.indexOf(error);
    final question = _messages
        .take(index == -1 ? _messages.length : index)
        .whereType<UserMessage>()
        .lastOrNull;
    if (question == null) return;
    setState(() => _messages.remove(error));
    _runConversation(question.content);
  }

  void _toggleThinking(ThinkingMessage thinking) {
    final index = _messages.indexWhere((m) => m.id == thinking.id);
    if (index == -1) return;
    setState(() => _messages[index] = thinking.copyWithThinking(
          collapsed: !thinking.collapsed,
          // 记下用户手动操作过，自动折叠不再覆盖。
          userToggled: true,
        ));
  }

  /// 切换某回合的来源展开态。
  void _toggleSources(String turnKey) {
    setState(() {
      if (!_expandedSourceKeys.remove(turnKey)) _expandedSourceKeys.add(turnKey);
    });
  }

  Future<void> _copyAnswer(AssistantTextMessage text, String turnKey) async {
    await Clipboard.setData(ClipboardData(text: text.content));
    if (!mounted) return;
    setState(() => _copiedTurnKey = turnKey);
    Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copiedTurnKey = null);
    });
  }

  // ---------- 来源详情 ----------

  Future<void> _showSourceDetail(Map<String, dynamic> citation) async {
    final id = '${citation['id'] ?? ''}';
    final target = DownloadPolicy.resolve(
      source: citation['source'] as String?,
      id: id,
      downloadUrl: citation['downloadUrl'] as String?,
    );

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: NmTokens.bgCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(NmTokens.radius2xl)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: NmTokens.borderLight,
                    borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                  ),
                ),
              ),
              Text(
                citation['source'] == DownloadPolicy.sourceGenerated
                    ? '助理生成文件'
                    : '在线文件',
                style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
              ),
              const SizedBox(height: 6),
              Text(
                '${citation['title'] ?? citation['fileName'] ?? '未命名文件'}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: NmTokens.textPrimary,
                ),
              ),
              if (citation['groupName'] != null) ...[
                const SizedBox(height: 8),
                Text(
                  '来源群聊：${citation['groupName']}',
                  style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
                ),
              ],
              if (target == null) ...[
                const SizedBox(height: 12),
                const Text(
                  '该文件当前没有可用的下载地址。',
                  style: TextStyle(fontSize: 12, color: NmTokens.textMuted),
                ),
              ],
              const SizedBox(height: 16),
              if (target != null)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () async {
                      // 此前这里只解析出地址就 `pop()` 关掉抽屉——**并没有下载**，
                      // 用户拿不到任何文件。现在真正落盘。
                      //
                      // 先取地址：地址解析可能失败，失败时不该先关掉抽屉让用户
                      // 以为成功了。
                      final url = await _resolveDownloadUrl(target);
                      if (!sheetContext.mounted) return;
                      if (url == null) {
                        ScaffoldMessenger.of(sheetContext).showSnackBar(
                          const SnackBar(content: Text('无法获取下载地址')),
                        );
                        return;
                      }

                      final name = '${citation['title'] ?? citation['fileName'] ?? '下载文件'}';
                      setState(() => _downloading = true);
                      try {
                        final result = await _downloadService.download(
                          url: url,
                          fileName: name,
                          accountId: AuthStore.instance.accountIdSync,
                        );
                        if (!sheetContext.mounted) return;
                        Navigator.of(sheetContext).pop();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text('已保存到 ${result.path}'),
                          duration: const Duration(seconds: 4),
                        ));
                      } on DownloadException catch (e) {
                        if (!sheetContext.mounted) return;
                        ScaffoldMessenger.of(sheetContext)
                            .showSnackBar(SnackBar(content: Text(e.message)));
                      } finally {
                        if (mounted) setState(() => _downloading = false);
                      }
                    },
                    icon: _downloading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download, size: 18),
                    label: Text(_downloading ? '下载中…' : '下载'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(NmTokens.touchTarget),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 按策略解析最终地址：两条路由都要带鉴权去后端换取。
  Future<String?> _resolveDownloadUrl(DownloadTarget target) async {
    if (target.directUrl != null) return target.directUrl;
    final api = DocumentApi(widget.client);
    try {
      if (target.groupFileId != null) {
        final url = await api.downloadUrl(target.groupFileId!);
        return url.isEmpty ? null : url;
      }
      if (target.generatedId != null) {
        // 生成物走自己的路由：后端按 account_id 校验归属，
        // 不能用群文件接口（那是另一张表）。
        final url = await api.generatedDownloadUrl(target.generatedId!);
        return url.isEmpty ? null : url;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  // ---------- 文档提案 ----------

  /// 文档提案：服务端尚未生成文件，等待用户确认。
  ///
  /// 副作用发生在服务端——模型只产出提案（Spec G3）。这里做两件事：
  /// 1. 调对应的生成/转换接口；
  /// 2. 把结果作为一条带下载信息的新消息追加，让用户能直接取走文件。
  ///
  /// **跨会话防串扰**：生成过程可能跨会话切换，返回后若已切走则丢弃结果。
  Future<void> _confirmProposal(Map<String, dynamic> proposal) async {
    if (_generating) return;
    setState(() => _generating = true);

    final sessionAtStart = _conversationId;
    final api = DocumentApi(widget.client);

    try {
      final action = '${proposal['action'] ?? 'generate_document'}';
      final GeneratedDocument result;
      if (action == 'convert_document') {
        result = await api.convert(
          '${proposal['referenceFileId'] ?? ''}',
          '${proposal['targetFormat'] ?? 'pdf'}',
        );
      } else if (action == 'create_document') {
        // 从零创建：没有参考文件。「帮我写份周报」走的就是这条。
        final kind = '${proposal['outputKind'] ?? 'docx'}';
        result = await api.create(
          fileName: '${proposal['fileName'] ?? '新建文档.$kind'}',
          outputKind: kind,
          createContent: (proposal['createContent'] as Map<String, dynamic>?) ?? const {},
        );
      } else {
        final kind = '${proposal['outputKind'] ?? 'docx'}';
        result = await api.generate(
          referenceFileId: '${proposal['referenceFileId'] ?? ''}',
          fileName: '${proposal['fileName'] ?? '生成文档.$kind'}',
          outputKind: kind,
          content: (proposal['content'] as Map<String, dynamic>?) ?? const {},
        );
      }

      if (!mounted) return;
      if (sessionAtStart != _conversationId) return;

      setState(() {
        _proposals.remove(proposal);
        _messages.add(AssistantTextMessage(
          id: _nextId('ai'),
          content: '已生成《${result.fileName}》，可在下方下载。',
          status: ChatStatus.done,
          citations: [
            {
              'type': 'file',
              'id': result.id,
              'title': result.fileName,
              'source': 'GENERATED',
              'downloadUrl': result.downloadUrl,
            }
          ],
        ));
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('生成失败：$e')));
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  void _dismissProposal(Map<String, dynamic> proposal) {
    setState(() => _proposals.remove(proposal));
  }

  /// H5 `ChatProposal.vue`：待确认的文档方案。
  ///
  /// 三种动作的文案必须区分：从零创建、按模板填充、格式转换对用户是
  /// 三件不同的事，统一显示"生成文档"会让用户不知道点下去会发生什么
  /// （尤其是从零创建没有参考文件，说成"按文件生成"会让人以为选错了）。
  Widget _proposalCard(Map<String, dynamic> data) {
    final action = '${data['action'] ?? 'generate_document'}';
    final kind = '${data['outputKind'] ?? data['targetFormat'] ?? ''}';
    final (actionLabel, _) = proposalActionLabels(action);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NmTokens.bgCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        border: Border.all(color: NmTokens.orange100),
        boxShadow: NmTokens.shadowCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.description_outlined, size: 19, color: NmTokens.orange700),
              SizedBox(width: 8),
              Text(
                '待确认的文档方案',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: NmTokens.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${data['fileName'] ?? '未命名文档'}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: NmTokens.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$actionLabel${kind.isEmpty ? '' : ' · $kind'}',
            style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              TextButton(
                onPressed: _generating ? null : () => _dismissProposal(data),
                style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                child: const Text('取消'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _generating ? null : () => _confirmProposal(data),
                style: FilledButton.styleFrom(
                  backgroundColor: NmTokens.orange600,
                  minimumSize: const Size(112, NmTokens.touchTarget),
                ),
                child: Text(
                  _generating ? '处理中…' : proposalActionLabels(action).$2,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- 输入器 ----------

  Future<void> _pickReferenceFiles() async {
    final picked = await ReferenceFilePicker.show(
      context,
      client: widget.client,
      multiSelect: true,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _referenceFiles
        ..clear()
        ..addAll(picked);
    });
  }

  /// H5 `ChatComposer` 的「添加到对话」工具抽屉。
  Future<void> _showComposerTools() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: NmTokens.bgCard,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(NmTokens.radius2xl)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '添加到对话',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: NmTokens.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '选择后会附在下一条消息中发送',
                style: TextStyle(fontSize: 12, color: NmTokens.textMuted),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pickReferenceFiles();
                },
                borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  decoration: BoxDecoration(
                    color: NmTokens.orange50,
                    border: Border.all(color: NmTokens.orange100),
                    borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.folder_open_outlined, size: 21, color: NmTokens.orange600),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '在线文件',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: NmTokens.textPrimary,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '从已同步文件中选择参考资料',
                              style: TextStyle(fontSize: 11, color: NmTokens.textMuted),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, size: 18, color: NmTokens.orange600),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- 渲染 ----------

  @override
  Widget build(BuildContext context) {
    // 圆角、底色、拖拽条由 `NmBottomSheet` 外壳提供。这里**不得**重复，
    // 否则会出现"套了两层"的观感（曾同时由外壳与 _header 各画一条拖拽条）。
    return Column(
      children: [
        _header(context),
        Expanded(child: _thread()),
        _composer(),
      ],
    );
  }

  /// H5 `.chat-header`：历史 / 标题 / 新建。
  Widget _header(BuildContext context) {
    return Column(
      children: [
        // 拖拽条不在这里画——它属于 NmBottomSheet 外壳，重复会出现两条。
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Row(
            children: [
              IconButton(
                onPressed: widget.onOpenHistory == null
                    ? null
                    : () => widget.onOpenHistory!(context),
                icon: const Icon(Icons.history, size: 21),
                color: NmTokens.textSecondary,
                tooltip: '历史对话',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _title.isEmpty ? '专属助理' : _title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: NmTokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _streaming ? '正在回答' : 'NeverMiss',
                      style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _startNew,
                icon: const Icon(Icons.add, size: 22),
                color: NmTokens.orange600,
                tooltip: '新建对话',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: NmTokens.borderLight),
      ],
    );
  }

  Widget _thread() {
    if (_loadingHistory) {
      return const NmStateView.loading(title: '正在加载对话…');
    }
    if (_messages.isEmpty && _tools.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: NmTokens.orange50,
                    borderRadius: BorderRadius.circular(NmTokens.radiusLg),
                  ),
                  child: const Icon(Icons.chat_bubble_outline,
                      size: 28, color: NmTokens.orange600),
                ),
                const SizedBox(height: 16),
                const Text(
                  '从一个问题开始',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: NmTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
          for (final prompt in kChatStarterPrompts)
            InkWell(
              onTap: () => _send(prompt),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: NmTokens.borderSoft)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        prompt,
                        style: const TextStyle(
                            fontSize: 13, color: NmTokens.textSecondary),
                      ),
                    ),
                    const Icon(Icons.chevron_right, size: 16, color: NmTokens.textMuted),
                  ],
                ),
              ),
            ),
        ],
      );
    }

    // 工具消息与其余消息一起分组——同一次回答属于同一个回合。
    final turns = groupIntoTurns([..._messages, ..._tools]);

    return Stack(
      children: [
        // 用 NotificationListener 捕获用户触摸/滚动意图。
        // 触摸即停止跟随——这是"流式时用户滑不动"的根治办法。
        NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification is UserScrollNotification) {
              // 记录方向：forward = 朝底部（最新），reverse = 朝上。
              _scrollDirection =
                  notification.direction == ScrollDirection.forward ? 1 : -1;
              if (_scrollDirection < 0) _onUserScrollStart();
            }
            return false;
          },
          child: ListView(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
            for (var i = 0; i < turns.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i == turns.length - 1 ? 0 : 20),
                child: ChatTurnView(
                  turn: turns[i],
                  copiedKey: _copiedTurnKey,
                  onToggleThinking: _toggleThinking,
                  onRetry: _retry,
                  onCitation: _showSourceDetail,
                  onCopyAnswer: (t) => _copyAnswer(t, turns[i].key),
                  sourcesExpanded: _expandedSourceKeys.contains(turns[i].key),
                  onToggleSources: () => _toggleSources(turns[i].key),
                ),
              ),
              for (final proposal in _proposals)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: _proposalCard(proposal),
                ),
            ],
          ),
        ),
        // H5：上滑（暂停跟随）后提示「最新内容」，点击可回到最新。
        if (!_following)
          Positioned(
            bottom: 12,
            left: 0,
            right: 0,
            child: Center(
              child: FilledButton.icon(
                onPressed: _jumpToLatest,
                icon: const Icon(Icons.arrow_downward, size: 16),
                label: const Text('最新内容', style: TextStyle(fontSize: 12)),
                style: FilledButton.styleFrom(
                  backgroundColor: NmTokens.orange600,
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// H5 `ChatComposer.vue`。
  Widget _composer() {
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_referenceFiles.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in _referenceFiles)
                    Chip(
                      label: Text(f.name, style: const TextStyle(fontSize: 11)),
                      onDeleted: () => setState(() => _referenceFiles.remove(f)),
                      deleteIcon: const Icon(Icons.close, size: 14),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: NmTokens.bgSoft,
                      side: const BorderSide(color: NmTokens.borderSoft),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Container(
              padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
              decoration: BoxDecoration(
                color: NmTokens.bgCard,
                border: Border.all(color: NmTokens.borderSoft),
                borderRadius: BorderRadius.circular(NmTokens.radiusXl),
                boxShadow: const [
                  BoxShadow(color: Color(0x120F172A), offset: Offset(0, 4), blurRadius: 16),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    onPressed: _streaming ? null : _showComposerTools,
                    icon: const Icon(Icons.add_rounded, size: 24),
                    color: NmTokens.orange600,
                    tooltip: '添加到对话',
                    constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                    padding: EdgeInsets.zero,
                  ),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.newline,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(
                          fontSize: 15, height: 1.4, color: NmTokens.textPrimary),
                      decoration: const InputDecoration(
                        hintText: '向助理提问…',
                        hintStyle:
                            TextStyle(fontSize: 14, color: NmTokens.textPlaceholder),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  SizedBox(
                    width: 42,
                    height: 42,
                    child: _streaming
                        ? IconButton(
                            onPressed: _stop,
                            icon: const Icon(Icons.stop_rounded, size: 20),
                            color: NmTokens.textInverse,
                            tooltip: '停止生成',
                            style: IconButton.styleFrom(
                              backgroundColor: NmTokens.red600,
                              shape: const CircleBorder(),
                            ),
                            padding: EdgeInsets.zero,
                          )
                        : Builder(
                            builder: (context) {
                              // 有文字时按钮变橙底**且箭头变白**；无文字时灰底灰箭头。
                              //
                              // 直接给 `IconButton` 的 `color` 传固定值不够：
                              // 禁用态会走 `disabledForegroundColor`，而重建时
                              // 图标颜色未必跟着状态一起重算——实测出现过
                              // "有文字但箭头仍是灰色"。这里按状态显式取色。
                              final hasText = _controller.text.trim().isNotEmpty;
                              return IconButton(
                                onPressed:
                                    hasText ? () => _send(_controller.text) : null,
                                icon: Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 20,
                                  color: hasText
                                      ? NmTokens.textInverse
                                      : NmTokens.textMuted,
                                ),
                                tooltip: '发送',
                                style: IconButton.styleFrom(
                                  backgroundColor:
                                      hasText ? NmTokens.orange600 : NmTokens.gray200,
                                  shape: const CircleBorder(),
                                ),
                                padding: EdgeInsets.zero,
                              );
                            },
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
}
