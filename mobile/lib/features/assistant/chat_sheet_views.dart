part of 'chat_sheet.dart';

extension _ChatSheetViews on _ChatSheetState {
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
                      onDeleted: () => _update(() => _referenceFiles.remove(f)),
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
                      onChanged: (_) => _update(() {}),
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
