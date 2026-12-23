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
                      _update(() => _downloading = true);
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
                        if (mounted) _update(() => _downloading = false);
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

  // ---------- 输入器 ----------

  Future<void> _pickReferenceFiles() async {
    final picked = await ReferenceFilePicker.show(
      context,
      client: widget.client,
      multiSelect: true,
    );
    if (picked == null || !mounted) return;
    _update(() {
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
}
