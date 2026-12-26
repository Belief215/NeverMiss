part of 'chat_sheet.dart';

extension _ChatSheetActions on _ChatSheetState {
  void _toggleThinking(ThinkingMessage thinking) {
    final index = _messages.indexWhere((m) => m.id == thinking.id);
    if (index == -1) return;
    _update(() => _messages[index] = thinking.copyWithThinking(
          collapsed: !thinking.collapsed,
          // 记下用户手动操作过，自动折叠不再覆盖。
          userToggled: true,
        ));
  }

  /// 切换某回合的来源展开态。
  void _toggleSources(String turnKey) {
    _update(() {
      if (!_expandedSourceKeys.remove(turnKey)) _expandedSourceKeys.add(turnKey);
    });
  }

  Future<void> _copyAnswer(AssistantTextMessage text, String turnKey) async {
    await Clipboard.setData(ClipboardData(text: text.content));
    if (!mounted) return;
    _update(() => _copiedTurnKey = turnKey);
    Timer(const Duration(milliseconds: 1600), () {
      if (mounted) _update(() => _copiedTurnKey = null);
    });
  }

  /// 打开历史列表并在当前聊天抽屉原地切换会话（不叠开新的全屏抽屉）。
  Future<void> _openHistoryPicker() async {
    final opener = widget.onOpenHistory;
    if (opener == null) return;
    final picked = await opener(context);
    if (picked == null || !mounted) return;
    if (picked.id == _conversationId) {
      if (picked.title != _title) _update(() => _title = picked.title);
      return;
    }
    _clearOrchestration();
    _update(() {
      _conversationId = picked.id;
      _title = picked.title;
      _referenceFiles.clear();
      _proposals.clear();
      _controller.clear();
    });
    await _loadHistory();
  }

  // ---------- 来源详情 ----------

  Future<void> _showSourceDetail(Map<String, dynamic> citation) async {
    final hostContext = context;
    await SourceDetailSheet.show(
      hostContext,
      client: widget.client,
      citation: citation,
      downloadService: _downloadService,
      onSaved: (path) {
        if (!mounted) return;
        ScaffoldMessenger.of(hostContext).showSnackBar(
          SnackBar(
            content: Text('已保存到 $path'),
            duration: const Duration(seconds: 4),
          ),
        );
      },
    );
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
    _update(() => _generating = true);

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

      _update(() {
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
      if (mounted) _update(() => _generating = false);
    }
  }

  void _dismissProposal(Map<String, dynamic> proposal) {
    _update(() => _proposals.remove(proposal));
  }

  /// 待确认的文档方案卡片（统一品牌钴蓝与发丝白卡）。
  Widget _proposalCard(Map<String, dynamic> data) {
    final c = context.nmColors;
    final action = '${data['action'] ?? 'generate_document'}';
    final kind = '${data['outputKind'] ?? data['targetFormat'] ?? ''}';
    final (actionLabel, confirmLabel) = proposalActionLabels(action);
    return NmCard(
      margin: const EdgeInsets.symmetric(vertical: NmSpace.xs),
      borderColor: c.brandBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.brandSoft,
                  borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                ),
                child: Icon(
                  Icons.description_outlined,
                  size: 16,
                  color: c.brand,
                ),
              ),
              const SizedBox(width: NmSpace.xs),
              Text(
                '待确认的文档方案',
                style: NmTextStyles.bodyStrong.copyWith(color: c.inkPrimary),
              ),
            ],
          ),
          const SizedBox(height: NmSpace.sm),
          Text(
            '${data['fileName'] ?? '未命名文档'}',
            style: NmTextStyles.cardTitle.copyWith(color: c.inkPrimary),
          ),
          const SizedBox(height: NmSpace.xxs),
          Text(
            '$actionLabel${kind.isEmpty ? '' : ' · $kind'}',
            style: NmTextStyles.caption.copyWith(color: c.inkMuted),
          ),
          const SizedBox(height: NmSpace.md),
          Row(
            children: [
              TextButton(
                onPressed: _generating ? null : () => _dismissProposal(data),
                style: TextButton.styleFrom(
                  foregroundColor: c.inkSecondary,
                  minimumSize: const Size(64, NmTokens.touchTarget),
                ),
                child: const Text('取消'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _generating ? null : () => _confirmProposal(data),
                style: FilledButton.styleFrom(
                  backgroundColor: c.brand,
                  minimumSize: const Size(112, NmTokens.touchTarget),
                ),
                child: Text(_generating ? '处理中…' : confirmLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- 参考文件附件 ----------

  /// 一步直达参考文件选择器：回显当前已选文件，取消不改动，确认同步最新列表。
  Future<void> _pickReferenceFiles() async {
    final picked = await ReferenceFilePicker.show(
      context,
      client: widget.client,
      multiSelect: true,
      initialSelected: _referenceFiles,
    );
    if (picked == null || !mounted) return;
    _update(() {
      _referenceFiles
        ..clear()
        ..addAll(picked);
    });
  }
}
