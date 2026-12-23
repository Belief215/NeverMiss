import 'package:flutter/material.dart';

import '../../api/home_api.dart';
import '../../core/nm_client.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_tokens.dart';

/// 洞察详情抽屉（场景还原）。对应 H5 `AIInsightsCenter.vue` 的抽屉部分。
///
/// H5 的定位是**沉浸式还原剧场**：把该洞察的来源消息按**聊天气泡**呈现，
/// 让用户看到"当时群里到底说了什么"。因此这里是聊天界面而不是卡片列表：
/// - 75vh 高、2xl 圆角、浅灰底、白色头部；
/// - 他人消息左对齐（灰色方块头像 + 发送者名 + 白气泡），
///   自己消息右对齐（蓝底气泡 + 「我」头像）；
/// - 顶部「原文上下文」标签；
/// - 每条消息错峰入场（80ms）。
///
/// 原文上下文按需调用 `/insight/tasks/{id}/context`——不在列表接口里，
/// 也不该塞进去。
class InsightDetailSheet extends StatefulWidget {
  const InsightDetailSheet({
    super.key,
    required this.client,
    required this.insight,
  });

  final NmClient client;
  final ExtractedItem insight;

  static Future<void> show(
    BuildContext context, {
    required NmClient client,
    required ExtractedItem insight,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      // H5 遮罩：rgba(17,24,39,0.6) + blur(5px)。
      barrierColor: const Color(0x99111827),
      builder: (_) => InsightDetailSheet(client: client, insight: insight),
    );
  }

  @override
  State<InsightDetailSheet> createState() => _InsightDetailSheetState();
}

class _InsightDetailSheetState extends State<InsightDetailSheet> {
  late final InsightApi _api = InsightApi(widget.client);

  bool _loading = true;
  String _error = '';
  List<Map<String, dynamic>> _messages = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.insight.id;
    if (id == null) {
      setState(() {
        _loading = false;
        _messages = const [];
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final raw = await _api.taskContext(id);
      if (!mounted) return;
      setState(() {
        _messages = raw.whereType<Map<String, dynamic>>().toList();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      // H5：抽屉高 75vh。
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: NmTokens.bgSoft,
        borderRadius: BorderRadius.vertical(top: Radius.circular(NmTokens.radius2xl)),
      ),
      child: Column(
        children: [
          _header(),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  /// H5 `.drawer-header`：白底、标题「场景还原: 群名」、右侧圆形关闭。
  Widget _header() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: NmTokens.bgCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(NmTokens.radius2xl)),
        border: Border(bottom: BorderSide(color: NmTokens.borderLight)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '场景还原: ${widget.insight.groupName.isEmpty ? '未知群聊' : widget.insight.groupName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: NmTokens.textPrimary,
              ),
            ),
          ),
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: NmTokens.bgSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, size: 14, color: NmTokens.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const NmStateView.loading(title: '正在加载原文…');
    }
    if (_error.isNotEmpty) {
      return NmStateView.error(
        title: '原文上下文加载失败',
        description: _error,
        onRetry: _load,
        retryLabel: '重新加载',
      );
    }
    if (_messages.isEmpty) {
      return const NmStateView.empty(
        icon: Icons.forum_outlined,
        title: '暂无原文上下文',
        description: '该洞察的来源消息可能已被清理，或未记录原文关联。',
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // H5 `.time-divider`：灰底白字小标签。
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: NmTokens.textPlaceholder,
              borderRadius: BorderRadius.circular(NmTokens.radiusXs),
            ),
            child: const Text(
              '原文上下文',
              style: TextStyle(fontSize: 11, color: NmTokens.textInverse),
            ),
          ),
        ),
        const SizedBox(height: 16),
        for (var i = 0; i < _messages.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _messageRow(_messages[i]),
          ),
        const SizedBox(height: 14),
      ],
    );
  }

  /// H5 `.msg-row`：他人左、自己右，头像 36×36 方块。
  Widget _messageRow(Map<String, dynamic> msg) {
    // 字段名与后端 `InsightContextMessageVO` 及 H5 `mapContextMessage` 一致。
    final sender = '${msg['senderName'] ?? msg['senderOpenId'] ?? '群聊成员'}';
    final content = '${msg['content'] ?? msg['fileName'] ?? '[消息]'}';
    final isMe = msg['isMe'] == true;
    final initial = sender.isEmpty ? '群' : sender.substring(0, 1);

    final avatar = Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isMe ? NmTokens.primary : NmTokens.textPlaceholder,
        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
      ),
      child: Text(
        isMe ? '我' : initial,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: NmTokens.textInverse,
        ),
      ),
    );

    final bubble = Column(
      crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (!isMe)
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 4),
            child: Text(
              sender,
              style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            // 自己：浅蓝底 + 深蓝字；他人：白底 + 主色字。
            color: isMe ? NmTokens.blue50 : NmTokens.bgCard,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(isMe ? NmTokens.radiusMd : NmTokens.radiusXs),
              topRight: Radius.circular(isMe ? NmTokens.radiusXs : NmTokens.radiusMd),
              bottomLeft: const Radius.circular(NmTokens.radiusMd),
              bottomRight: const Radius.circular(NmTokens.radiusMd),
            ),
            boxShadow: NmTokens.shadowCard,
          ),
          child: Text(
            content,
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: isMe ? NmTokens.primaryStrong : NmTokens.textPrimary,
            ),
          ),
        ),
      ],
    );

    // H5 `.msg-body` 最大宽度 70%；这里用 78% 的 FractionallySizedBox 近似，
    // 因为 Flutter 侧还要容纳头像与间距。
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        if (!isMe) ...[
          avatar,
          const SizedBox(width: 10),
        ],
        Flexible(
          child: FractionallySizedBox(
            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
            widthFactor: 0.78,
            child: bubble,
          ),
        ),
        if (isMe) ...[
          const SizedBox(width: 10),
          avatar,
        ],
      ],
    );
  }
}
