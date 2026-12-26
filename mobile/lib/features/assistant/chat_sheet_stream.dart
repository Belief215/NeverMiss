part of 'chat_sheet.dart';

extension _ChatSheetStream on _ChatSheetState {
  // ---------- 发送与流式 ----------

  void _send(String text) {
    final content = text.trim();
    if (content.isEmpty || _streaming) return;
    // **发送后收起键盘**：用户已表达完意图，键盘继续占着半屏只会压缩
    // 回答的可视区域（H5 同样在发送时收起）。
    FocusScope.of(context).unfocus();
    _controller.clear();
    _update(() {
      if (_title.isEmpty) _title = generateConversationTitle(content);
    });
    _runConversation(content);
  }

  void _startNew() {
    _clearOrchestration();
    _update(() {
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

  Future<void> _runConversation(
    String question, {
    List<FileInfo>? explicitRefs,
  }) async {
    final token = ++_orchestration;
    _settled = false;

    final attachedRefs = List<FileInfo>.of(explicitRefs ?? _referenceFiles);
    final attachedMaps = <Map<String, dynamic>>[
      for (final f in attachedRefs)
        {
          'id': f.id,
          'name': f.name,
          'fileName': f.name,
          'source': f.source,
          'size': f.size,
        },
    ];

    final thinking = ThinkingMessage(
      id: _nextId('think'),
      thinkingText: '',
      status: ChatStatus.streaming,
      // 新回复的初始展开态由偏好决定（设置页可关）。
      collapsed: !_expandThinking,
    );
    _update(() {
      _messages.add(UserMessage(
        id: _nextId('user'),
        content: question,
        references: attachedMaps,
      ));
      _messages.add(thinking);
      // 发送后立即清空待发附件区，避免同一批文件被黏附到后续所有提问。
      if (explicitRefs == null) _referenceFiles.clear();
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
      _update(() => _messages.add(created));
      return created;
    }

    /// 回答开始生成 → 折叠思考（用户手动操作过则尊重用户）。
    void collapseThinking() {
      final index = _messages.indexWhere((m) => m.id == thinking.id);
      if (index == -1) return;
      final current = _messages[index] as ThinkingMessage;
      if (current.userToggled) return;
      _update(() => _messages[index] = current.copyWithThinking(collapsed: true));
    }

    void patch(String id, ChatMessage Function(ChatMessage old) update) {
      final index = _messages.indexWhere((m) => m.id == id);
      if (index == -1) return;
      _update(() => _messages[index] = update(_messages[index]));
    }

    // 带上最近 20 条完整多轮对话上下文（包含用户与助理消息），避免丢失模型前文或截断最新提问。
    final historyMessages = <Map<String, String>>[
      for (final m in _messages)
        if (m is UserMessage)
          {'role': 'user', 'content': m.content}
        else if (m is AssistantTextMessage && m.content.trim().isNotEmpty)
          {'role': 'assistant', 'content': m.content},
    ];
    final recentMessages = historyMessages.length > 20
        ? historyMessages.sublist(historyMessages.length - 20)
        : historyMessages;

    final payload = <String, dynamic>{
      // 始终下发：后端以此建立/更新会话记录。H5 同样始终发送
      // （`conversationId: activeSessionId.value`）。
      if (_conversationId != null) 'conversationId': _conversationId,
      if (attachedRefs.isNotEmpty)
        'referenceFileIds': [for (final f in attachedRefs) f.id],
      'messages': recentMessages,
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
            _update(() => _tools.add(ToolCallMessage(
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
            _update(() => _proposals.add(data));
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
        _update(() {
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

  /// 终止时定稿思考块。对应 H5 `onDone`：
  /// **有真实思考内容才保留**，否则删除占位而不是编造一段。
  void _finalizeThinking(String thinkingId, Map<String, dynamic> data) {
    final index = _messages.indexWhere((m) => m.id == thinkingId);
    if (index == -1) return;
    final current = _messages[index] as ThinkingMessage;
    final reasoning = '${data['reasoning'] ?? current.thinkingText}';
    if (reasoning.isEmpty) {
      _update(() => _messages.removeAt(index));
      return;
    }
    _update(() => _messages[index] = current.copyWithThinking(
          status: ChatStatus.done,
          thinkingText: reasoning,
          durationMs:
              data['thinkingDurationMs'] is int ? data['thinkingDurationMs'] as int : 0,
          collapsed: current.userToggled ? current.collapsed : true,
        ));
  }

  void _failTurn(String thinkingId, String message) {
    final index = _messages.indexWhere((m) => m.id == thinkingId);
    _update(() {
      if (index != -1) _messages.removeAt(index);
      _messages.add(ErrorMessage(id: _nextId('err'), errorText: message));
    });
  }

  void _stop() {
    _clearOrchestration();
    _update(() {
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
    _update(() => _messages.remove(error));
    _runConversation(question.content);
  }
}

ToolStatus _toolStatusOf(String raw) {
  switch (raw) {
    case 'failed':
      return ToolStatus.failed;
    case 'running':
      return ToolStatus.running;
    default:
      return ToolStatus.success;
  }
}
