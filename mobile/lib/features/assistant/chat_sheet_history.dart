part of 'chat_sheet.dart';

extension _ChatSheetHistory on _ChatSheetState {
  // ---------- 历史加载 ----------

  Future<void> _loadHistory() async {
    final id = _conversationId;
    if (id == null) return;
    final token = _orchestration;
    _update(() {
      _expandedSourceKeys.clear();
      _loadingHistory = true;
      _messages.clear();
      _tools.clear();
      _proposals.clear();
    });

    try {
      final raw = await _api.messages(id);
      if (!mounted || token != _orchestration) return;
      _update(() => _messages.addAll(_restoreMessages(raw)));
      _scrollToBottom();
    } catch (e) {
      if (!mounted || token != _orchestration) return;
      _update(() => _messages
          .add(ErrorMessage(id: _nextId('err'), errorText: '会话加载失败：$e')));
    } finally {
      if (mounted && token == _orchestration) {
        _update(() => _loadingHistory = false);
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
    _update(() {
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
    String? renderedTextId;
    final events = data['events'];
    if (events is List) {
      for (final raw in events) {
        if (!mounted || token != _orchestration) return;
        if (raw is! Map<String, dynamic>) continue;
        final type = '${raw['type'] ?? ''}';
        if (type == 'document_proposal') {
          _update(() => _proposals.add(raw));
        } else if (type == 'tool_call') {
          _update(() => _tools.add(ToolCallMessage(
                id: _nextId('tool'),
                toolName: '${raw['tool'] ?? 'tool'}',
                label: '${raw['label'] ?? '查询'}',
                toolStatus: _toolStatusOf('${raw['status'] ?? 'success'}'),
                summary: '${raw['summary'] ?? ''}',
                status:
                    raw['status'] == 'failed' ? ChatStatus.failed : ChatStatus.done,
              )));
        } else if (type == 'text') {
          renderedTextId = await _typewriter('${raw['content'] ?? ''}', token);
        }
      }
    }

    final text = '${data['text'] ?? ''}';
    if (text.isNotEmpty && renderedTextId == null) {
      renderedTextId = await _typewriter(text, token);
    }

    final citationsRaw = data['citations'];
    final citations = citationsRaw is List
        ? citationsRaw.whereType<Map<String, dynamic>>().toList()
        : const <Map<String, dynamic>>[];
    if (renderedTextId != null && citations.isNotEmpty && mounted && token == _orchestration) {
      final idx = _messages.indexWhere((m) => m.id == renderedTextId);
      if (idx != -1 && _messages[idx] is AssistantTextMessage) {
        final msg = _messages[idx] as AssistantTextMessage;
        _update(() => _messages[idx] = msg.copyWithText(citations: citations));
      }
    }

    final reasoning = '${data['reasoning'] ?? ''}';
    if (reasoning.isNotEmpty) {
      final thinking = _messages.whereType<ThinkingMessage>().lastOrNull;
      if (thinking != null) {
        final index = _messages.indexOf(thinking);
        _update(() => _messages[index] = thinking.copyWithThinking(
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
  Future<String> _typewriter(String fullText, int token) async {
    final message = AssistantTextMessage(
      id: _nextId('ai'),
      content: '',
      status: ChatStatus.streaming,
      streaming: true,
    );
    _update(() => _messages.add(message));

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
        _update(() => _messages[index] = message.copyWithText(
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
    return message.id;
  }
}
