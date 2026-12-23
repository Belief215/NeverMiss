part of 'history_detail_sheet.dart';

extension _HistoryDetailContext on _HistoryDetailSheetState {
  /// 原始上下文：可折叠，按需加载。
  ///
  /// 失败时**不关闭详情**，只局部提示并可重试——这是 H5 的行为，
  /// 也是正确做法：原文拿不到不该让整条记录变得不可读。
  Widget _contextSection() {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: NmTokens.borderSoft),
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: _toggleContext,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: NmTokens.indigo50,
                      borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                    ),
                    child: const Icon(Icons.info_outline, size: 20, color: NmTokens.indigo600),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '原始上下文',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: NmTokens.textPrimary,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          '回到消息发生的地方',
                          style: TextStyle(fontSize: 11, color: NmTokens.textMuted),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _contextOpen ? '收起' : '查看',
                    style: const TextStyle(fontSize: 12, color: NmTokens.indigo600),
                  ),
                  const Icon(Icons.chevron_right, size: 16, color: NmTokens.indigo600),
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        color: NmTokens.bgSoft,
        border: Border(top: BorderSide(color: NmTokens.borderSoft)),
      ),
      child: _contextContent(),
    );
  }

  Widget _contextContent() {
    if (_contextLoading) {
      return const NmStateView.loading(title: '正在加载关联消息…');
    }
    if (_contextError) {
      return Row(
        children: [
          const Expanded(
            child: Text(
              '原文暂时无法加载',
              style: TextStyle(fontSize: 12, color: NmTokens.textMuted),
            ),
          ),
          TextButton(onPressed: _loadContext, child: const Text('重试')),
        ],
      );
    }
    if (_contextLoaded && _messages.isEmpty) {
      return const Text(
        '未找到关联的原始消息',
        style: TextStyle(fontSize: 12, color: NmTokens.textMuted),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '关联消息 · ${_messages.length} 条',
          style: const TextStyle(fontSize: 12, color: NmTokens.textMuted),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < _messages.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == _messages.length - 1 ? 0 : 18),
            child: _messageRow(_messages[i]),
          ),
      ],
    );
  }

  /// H5 `.context-row`：头像首字 + 发送者 + 时间，下方是白色气泡。
  Widget _messageRow(Map<String, dynamic> msg) {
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
                color: NmTokens.indigo50,
                borderRadius: BorderRadius.circular(NmTokens.radiusSm),
              ),
              child: Text(
                sender.isEmpty ? '未' : sender.substring(0, 1),
                style: const TextStyle(fontSize: 11, color: NmTokens.indigo600),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                sender.isEmpty ? '未知发送者' : sender,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: NmTokens.textPrimary,
                ),
              ),
            ),
            if (time.isNotEmpty)
              Text(time, style: const TextStyle(fontSize: 11, color: NmTokens.textPlaceholder)),
          ],
        ),
        const SizedBox(height: 8),
        // H5 `.context-message`：左上角小圆角，其余 12px——形成"气泡指向头像"。
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: NmTokens.bgCard,
            border: Border.all(color: NmTokens.borderSoft),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(0),
              topRight: Radius.circular(NmTokens.radiusMd),
              bottomLeft: Radius.circular(NmTokens.radiusMd),
              bottomRight: Radius.circular(NmTokens.radiusMd),
            ),
          ),
          child: Text(
            content,
            style: const TextStyle(
              fontSize: 13,
              height: 1.8,
              color: NmTokens.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}
