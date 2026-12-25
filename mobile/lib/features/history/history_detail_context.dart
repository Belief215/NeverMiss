part of 'history_detail_sheet.dart';

extension _HistoryDetailContext on _HistoryDetailSheetState {
  /// 原始上下文：可折叠，按需加载；失败时不关闭详情，只局部提示并可重试。
  Widget _contextSection() {
    final c = context.nmColors;
    return Container(
      decoration: BoxDecoration(
        color: c.surfaceCard,
        border: Border.all(color: c.borderHairline),
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: _toggleContext,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: NmSpace.sm,
                vertical: 14,
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.brandSoft,
                      borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                    ),
                    child: Icon(
                      Icons.forum_outlined,
                      size: 18,
                      color: c.brand,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '原始上下文',
                          style: NmTextStyles.bodyStrong.copyWith(
                            color: c.inkPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '回到消息发生的地方',
                          style: NmTextStyles.caption.copyWith(
                            fontSize: 11.5,
                            color: c.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _contextOpen ? '收起' : '查看',
                    style: NmTextStyles.label.copyWith(color: c.brand),
                  ),
                  const SizedBox(width: 2),
                  AnimatedRotation(
                    turns: _contextOpen ? 0.25 : 0,
                    duration: NmTokens.motionFast,
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: c.brand,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_contextOpen) _contextBody(),
        ],
      ),
    );
  }

  Widget _contextBody() {
    final c = context.nmColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(NmSpace.sm),
      decoration: BoxDecoration(
        color: c.surfaceSubtle,
        border: Border(top: BorderSide(color: c.divider)),
      ),
      child: _contextContent(),
    );
  }

  Widget _contextContent() {
    final c = context.nmColors;
    if (_contextLoading) {
      return const NmStateView.loading(title: '正在加载关联消息…');
    }
    if (_contextError) {
      return Row(
        children: [
          Expanded(
            child: Text(
              '原文暂时无法加载',
              style: NmTextStyles.caption.copyWith(color: c.inkMuted),
            ),
          ),
          TextButton(onPressed: _loadContext, child: const Text('重试')),
        ],
      );
    }
    if (_contextLoaded && _messages.isEmpty) {
      return Text(
        '未找到关联的原始消息',
        style: NmTextStyles.caption.copyWith(color: c.inkMuted),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '关联消息 · ${_messages.length} 条',
          style: NmTextStyles.caption.copyWith(color: c.inkMuted),
        ),
        const SizedBox(height: NmSpace.sm),
        for (var i = 0; i < _messages.length; i++)
          Padding(
            padding: EdgeInsets.only(
              bottom: i == _messages.length - 1 ? 0 : NmSpace.md,
            ),
            child: _messageRow(_messages[i]),
          ),
      ],
    );
  }

  Widget _messageRow(Map<String, dynamic> msg) {
    final c = context.nmColors;
    final sender = '${msg['senderName'] ?? ''}';
    final content = '${msg['content'] ?? msg['fileName'] ?? '（无文本内容）'}';
    final time = '${msg['timeText'] ?? ''}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.brandSoft,
                borderRadius: BorderRadius.circular(NmTokens.radiusSm),
              ),
              child: Text(
                sender.isEmpty ? '未' : sender.substring(0, 1),
                style: NmTextStyles.micro.copyWith(
                  fontSize: 11,
                  letterSpacing: 0,
                  color: c.brand,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                sender.isEmpty ? '未知发送者' : sender,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NmTextStyles.label.copyWith(color: c.inkPrimary),
              ),
            ),
            if (time.isNotEmpty)
              Text(
                time,
                style: NmTextStyles.caption.copyWith(
                  fontSize: 11,
                  color: c.inkPlaceholder,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
        const SizedBox(height: NmSpace.xs),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(NmSpace.sm),
          decoration: BoxDecoration(
            color: c.surfaceCard,
            border: Border.all(color: c.borderHairline),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(NmTokens.radiusXs),
              topRight: Radius.circular(NmTokens.radiusMd),
              bottomLeft: Radius.circular(NmTokens.radiusMd),
              bottomRight: Radius.circular(NmTokens.radiusMd),
            ),
          ),
          child: Text(
            content,
            style: NmTextStyles.body.copyWith(
              fontSize: 13,
              height: 1.65,
              color: c.inkSecondary,
            ),
          ),
        ),
      ],
    );
  }
}
