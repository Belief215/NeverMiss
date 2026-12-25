part of 'chat_sheet.dart';

extension _ChatSheetViews on _ChatSheetState {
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

  Widget _thread() {
    final c = context.nmColors;
    if (_loadingHistory) {
      return const NmStateView.loading(title: '正在加载对话…');
    }
    if (_messages.isEmpty && _tools.isEmpty) {
      return ListView(
        physics: NmScrollPhysics.bouncing,
        padding: const EdgeInsets.all(NmSpace.lg),
        children: [
          Center(
            child: Column(
              children: [
                const SizedBox(height: NmSpace.md),
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.brandSoft,
                    border: Border.all(color: c.brandBorder),
                    borderRadius: BorderRadius.circular(NmTokens.radiusLg),
                  ),
                  child: Icon(Icons.auto_awesome, size: 26, color: c.brand),
                ),
                const SizedBox(height: NmSpace.md),
                Text(
                  '从一个问题开始',
                  style: NmTextStyles.pageTitle.copyWith(
                    fontSize: 20,
                    color: c.inkPrimary,
                  ),
                ),
                const SizedBox(height: NmSpace.lg),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: c.surfaceCard,
              borderRadius: BorderRadius.circular(NmTokens.radiusLg),
              border: Border.all(color: c.borderHairline),
              boxShadow: NmTokens.shadowSubtle,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < kChatStarterPrompts.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.divider),
                  InkWell(
                    onTap: () => _send(kChatStarterPrompts[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: NmSpace.md,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              kChatStarterPrompts[i],
                              style: NmTextStyles.body.copyWith(
                                color: c.inkSecondary,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: c.inkPlaceholder,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    final turns = groupIntoTurns([..._messages, ..._tools]);

    return Stack(
      children: [
        // 捕获用户主动上滑：触摸即暂停自动跟随，避免流式输出抢走滚动权。
        NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification is UserScrollNotification) {
              _scrollDirection =
                  notification.direction == ScrollDirection.forward ? 1 : -1;
              if (_scrollDirection < 0) _onUserScrollStart();
            }
            return false;
          },
          child: ListView(
            controller: _scrollController,
            physics: NmScrollPhysics.bouncing,
            padding: const EdgeInsets.fromLTRB(20, NmSpace.md, 20, NmSpace.xl),
            children: [
              for (var i = 0; i < turns.length; i++)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: i == turns.length - 1 ? 0 : NmSpace.lg,
                  ),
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
                  padding: const EdgeInsets.only(top: NmSpace.md),
                  child: _proposalCard(proposal),
                ),
            ],
          ),
        ),
        if (!_following)
          Positioned(
            bottom: NmSpace.sm,
            left: 0,
            right: 0,
            child: Center(
              child: FilledButton.icon(
                onPressed: _jumpToLatest,
                icon: const Icon(Icons.arrow_downward_rounded, size: 15),
                label: const Text('最新内容', style: TextStyle(fontSize: 12)),
                style: FilledButton.styleFrom(
                  backgroundColor: c.brand,
                  shape: const StadiumBorder(),
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _composer() {
    final c = context.nmColors;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_referenceFiles.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(NmSpace.md, NmSpace.xs, NmSpace.md, 4),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in _referenceFiles)
                    Chip(
                      label: Text(
                        f.name,
                        style: NmTextStyles.caption.copyWith(
                          fontSize: 11.5,
                          color: c.inkPrimary,
                        ),
                      ),
                      onDeleted: () => _update(() => _referenceFiles.remove(f)),
                      deleteIcon: Icon(Icons.close, size: 14, color: c.inkMuted),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: c.surfaceSubtle,
                      side: BorderSide(color: c.borderHairline),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(NmSpace.md, NmSpace.xs, NmSpace.md, NmSpace.sm),
            child: Container(
              padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
              decoration: BoxDecoration(
                color: c.surfaceCard,
                border: Border.all(color: c.borderHairline),
                borderRadius: BorderRadius.circular(NmTokens.radiusXl),
                boxShadow: NmTokens.shadowFloating,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    onPressed: _streaming ? null : _showComposerTools,
                    icon: const Icon(Icons.add_rounded, size: 23),
                    color: c.brand,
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
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.4,
                        color: c.inkPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: '向助理提问…',
                        hintStyle: TextStyle(
                          fontSize: 14,
                          color: c.inkPlaceholder,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: _streaming
                        ? IconButton(
                            onPressed: _stop,
                            icon: const Icon(Icons.stop_rounded, size: 19),
                            color: c.inkInverse,
                            tooltip: '停止生成',
                            style: IconButton.styleFrom(
                              backgroundColor: c.danger,
                              shape: const CircleBorder(),
                            ),
                            padding: EdgeInsets.zero,
                          )
                        : Builder(
                            builder: (ctx) {
                              final hasText = _controller.text.trim().isNotEmpty;
                              return IconButton(
                                onPressed:
                                    hasText ? () => _send(_controller.text) : null,
                                icon: Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 19,
                                  color: hasText ? c.inkInverse : c.inkMuted,
                                ),
                                tooltip: '发送',
                                style: IconButton.styleFrom(
                                  backgroundColor:
                                      hasText ? c.brand : c.surfaceSubtle,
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
