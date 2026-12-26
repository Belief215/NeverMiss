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
    final hostContext = context;

    await NmBottomSheet.showCompact<void>(
      hostContext,
      child: _SourceDetailSheetBody(
        citation: citation,
        hasTarget: target != null,
        resolveUrl:
            target == null ? null : () => _resolveDownloadUrl(target),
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

  /// 「添加到对话」紧凑抽屉（接入统一 `NmBottomSheet.showCompact` 窗口规范）。
  Future<void> _showComposerTools() async {
    await NmBottomSheet.showCompact<void>(
      context,
      child: Builder(
        builder: (sheetContext) {
          final c = sheetContext.nmColors;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '添加到对话',
                  style: NmTextStyles.sectionTitle.copyWith(
                    fontSize: 17,
                    color: c.inkPrimary,
                  ),
                ),
                const SizedBox(height: NmSpace.xxs),
                Text(
                  '选择后会附在下一条消息中发送',
                  style: NmTextStyles.caption.copyWith(color: c.inkMuted),
                ),
                const SizedBox(height: NmSpace.md),
                InkWell(
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _pickReferenceFiles();
                  },
                  borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: c.brandSoft,
                      border: Border.all(color: c.brandBorder),
                      borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.folder_open_outlined,
                          size: 20,
                          color: c.brand,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '在线文件',
                                style: NmTextStyles.bodyStrong.copyWith(
                                  color: c.inkPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '从已同步文件中选择参考资料',
                                style: NmTextStyles.caption.copyWith(
                                  color: c.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, size: 18, color: c.brand),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 来源详情抽屉独立状态组件：持有自身 `_downloading` 状态，避免父页 `setState`
/// 无法驱动 `showModalBottomSheet` 内部转圈与禁用态刷新。
class _SourceDetailSheetBody extends StatefulWidget {
  const _SourceDetailSheetBody({
    required this.citation,
    required this.hasTarget,
    required this.resolveUrl,
    required this.downloadService,
    required this.onSaved,
  });

  final Map<String, dynamic> citation;
  final bool hasTarget;
  final Future<String?> Function()? resolveUrl;
  final DownloadService downloadService;
  final ValueChanged<String> onSaved;

  @override
  State<_SourceDetailSheetBody> createState() => _SourceDetailSheetBodyState();
}

class _SourceDetailSheetBodyState extends State<_SourceDetailSheetBody> {
  bool _downloading = false;
  String _error = '';

  Future<void> _handleDownload() async {
    final resolver = widget.resolveUrl;
    if (_downloading || resolver == null) return;
    setState(() {
      _downloading = true;
      _error = '';
    });
    try {
      final url = await resolver();
      if (!mounted) return;
      if (url == null) {
        setState(() => _error = '无法获取下载地址，请稍后重试');
        return;
      }
      final name =
          '${widget.citation['title'] ?? widget.citation['fileName'] ?? '下载文件'}';
      final result = await widget.downloadService.download(
        url: url,
        fileName: name,
        accountId: AuthStore.instance.accountIdSync,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onSaved(result.path);
    } on DownloadException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '下载失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    final citation = widget.citation;
    final isGenerated = citation['source'] == DownloadPolicy.sourceGenerated;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NmBadge(
            label: isGenerated ? '助理生成文件' : '在线文件',
            tone: isGenerated ? NmBadgeTone.success : NmBadgeTone.brand,
            compact: true,
          ),
          const SizedBox(height: NmSpace.xs),
          Text(
            '${citation['title'] ?? citation['fileName'] ?? '未命名文件'}',
            style: NmTextStyles.sectionTitle.copyWith(color: c.inkPrimary),
          ),
          if (citation['groupName'] != null) ...[
            const SizedBox(height: NmSpace.xs),
            Text(
              '来源群聊：${citation['groupName']}',
              style: NmTextStyles.caption.copyWith(color: c.inkMuted),
            ),
          ],
          if (!widget.hasTarget) ...[
            const SizedBox(height: NmSpace.sm),
            Text(
              '该文件当前没有可用的下载地址。',
              style: NmTextStyles.caption.copyWith(color: c.inkMuted),
            ),
          ],
          if (_error.isNotEmpty) ...[
            const SizedBox(height: NmSpace.sm),
            NmNotice(
              tone: NmNoticeTone.error,
              child: Text(_error),
            ),
          ],
          const SizedBox(height: NmSpace.md),
          if (widget.hasTarget)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _downloading ? null : _handleDownload,
                icon: _downloading
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.inkInverse,
                        ),
                      )
                    : const Icon(Icons.download_rounded, size: 18),
                label: Text(_downloading ? '下载中…' : '下载'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(NmTokens.touchTarget),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
