import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';

import '../../api/assistant_api.dart';
import '../../api/document_api.dart';
import '../../core/auth_store.dart';
import '../../core/download_service.dart';
import '../../core/nm_client.dart';
import '../../core/nm_exception.dart';
import '../../core/preferences_store.dart';
import '../../models/nm_models.dart';
import '../../core/sse.dart'
    show TextDelta, ThinkingDelta, ToolCallEvent, DocumentProposalEvent, DoneEvent, ErrorEvent;
import '../../ui/nm_state.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';
import '../home/home_file_detail_sheet.dart' show homeFileTypeVisual;
import 'chat_models.dart';
import 'chat_turn_view.dart';
import 'conversation_list.dart';
import 'reference_file_picker.dart';
import 'source_detail_sheet.dart';

part 'chat_sheet_stream.dart';
part 'chat_sheet_history.dart';
part 'chat_sheet_actions.dart';
part 'chat_sheet_views.dart';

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

  /// 打开历史会话列表并返回选中的会话（由当前 ChatSheet 原地切换，不叠加抽屉路由）。
  final Future<ConversationItem?> Function(BuildContext sheetContext)?
      onOpenHistory;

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

  /// 正在生成文档提案。用于禁用按钮、避免重复提交。
  bool _generating = false;

  /// 文件落盘服务。默认写入应用专属目录（无需存储权限）。
  final DownloadService _downloadService = DownloadService();

  /// 流式时思考链是否默认展开（本机偏好，按账号隔离）。
  late bool _expandThinking;

  int _seed = 0;

  void _update(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    _conversationId = widget.initialConversationId ??
        // 新建会话也要有 ID，否则后端无法建档（见 newConversationId 的说明）。
        newConversationId();
    _title = widget.initialTitle;
    // 先同步取已预热偏好，避免点击快速提问首轮发消息时异步读盘尚未返回。
    final peeked = PreferencesStore.peek(AuthStore.instance.accountIdSync);
    _expandThinking = peeked?['expandThinkingWhileStreaming'] ??
        PreferencesStore.defaults['expandThinkingWhileStreaming'] ??
        true;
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
    final next = prefs['expandThinkingWhileStreaming'] ??
        PreferencesStore.defaults['expandThinkingWhileStreaming'] ??
        true;
    if (next != _expandThinking) {
      setState(() => _expandThinking = next);
    }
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

  /// 聊天抽屉顶栏：左侧清晰收起入口（全屏抽屉无顶部遮罩），中间标题与状态，右侧历史与新建。
  Widget _header(BuildContext context) {
    final c = context.nmColors;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(NmSpace.xs, 2, NmSpace.xs, NmSpace.xs),
          child: Row(
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 26),
                color: c.inkSecondary,
                tooltip: '收起对话',
                constraints: const BoxConstraints(
                  minWidth: NmTokens.touchTarget,
                  minHeight: NmTokens.touchTarget,
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _title.isEmpty ? '专属助理' : _title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NmTextStyles.sectionTitle.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _streaming ? '正在回答…' : 'NeverMiss',
                      style: NmTextStyles.micro.copyWith(
                        letterSpacing: 0,
                        color: _streaming ? c.brand : c.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.onOpenHistory != null)
                IconButton(
                  onPressed: _openHistoryPicker,
                  icon: const Icon(Icons.history_rounded, size: 21),
                  color: c.inkSecondary,
                  tooltip: '历史对话',
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: NmTokens.touchTarget,
                  ),
                ),
              IconButton(
                onPressed: _startNew,
                icon: const Icon(Icons.add_rounded, size: 22),
                color: c.brand,
                tooltip: '新建对话',
                constraints: const BoxConstraints(
                  minWidth: 40,
                  minHeight: NmTokens.touchTarget,
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: c.divider),
      ],
    );
  }
}
