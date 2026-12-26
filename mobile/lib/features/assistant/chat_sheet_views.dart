part of 'chat_sheet.dart';

extension _ChatSheetViews on _ChatSheetState {
  Widget _thread() {
    final c = context.nmColors;
    if (_loadingHistory) {
      return const NmStateView.loading(title: '正在加载对话…');
    }
    if (_messages.isEmpty && _tools.isEmpty) {
      return ListView(
        physics: NmScrollPhysics.sheet,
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
            physics: NmScrollPhysics.sheet,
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
          if (_referenceFiles.isNotEmpty) _pendingAttachmentsBar(c),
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
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      IconButton(
                        onPressed: _streaming ? null : _pickReferenceFiles,
                        icon: const Icon(Icons.attach_file_rounded, size: 21),
                        color: _referenceFiles.isNotEmpty ? c.brand : c.inkSecondary,
                        tooltip: '添加参考文件',
                        constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                        padding: EdgeInsets.zero,
                      ),
                      if (_referenceFiles.isNotEmpty)
                        Positioned(
                          right: 4,
                          top: 4,
                          child: IgnorePointer(
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: c.brand,
                                borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                              ),
                              child: Text(
                                '${_referenceFiles.length}',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: c.inkInverse,
                                  height: 1.1,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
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
                        hintText: _referenceFiles.isNotEmpty
                            ? '围绕已选参考文件提问…'
                            : '向助理提问…',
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

  /// 紧凑横向待发附件条：单行滚动不挤压聊天消息区，支持逐个移除。
  Widget _pendingAttachmentsBar(NmColors c) {
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: NmScrollPhysics.bouncing,
        padding: const EdgeInsets.fromLTRB(NmSpace.md, 4, NmSpace.md, 2),
        itemCount: _referenceFiles.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final f = _referenceFiles[i];
          final visual = homeFileTypeVisual(c, f.name);
          return Container(
            constraints: const BoxConstraints(maxWidth: 200),
            padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
            decoration: BoxDecoration(
              color: c.surfaceCard,
              borderRadius: BorderRadius.circular(NmTokens.radiusPill),
              border: Border.all(color: c.brandBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(visual.icon, size: 15, color: visual.fg),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    f.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NmTextStyles.caption.copyWith(
                      fontSize: 12,
                      color: c.inkPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                InkWell(
                  borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                  onTap: () => _update(() => _referenceFiles.remove(f)),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(Icons.close_rounded, size: 14, color: c.inkMuted),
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
