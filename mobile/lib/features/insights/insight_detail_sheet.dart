import 'package:flutter/material.dart';

import '../../api/home_api.dart';
import '../../core/nm_client.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_bottom_sheet.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

/// 洞察详情抽屉（场景还原，纳入 `NmBottomSheet` 统一窗口与侧滑返回规范）。
///
/// 按需调用 `/insight/tasks/{id}/context`，以克制现代聊天气泡还原来源上下文；
/// 提供可选的 [onArchive] 回调，在详情头部承接无障碍/非手势的「标记处理」入口。
class InsightDetailSheet extends StatefulWidget {
  const InsightDetailSheet({
    super.key,
    required this.client,
    required this.insight,
    this.onArchive,
  });

  final NmClient client;
  final ExtractedItem insight;
  final Future<bool> Function()? onArchive;

  static Future<void> show(
    BuildContext context, {
    required NmClient client,
    required ExtractedItem insight,
    Future<bool> Function()? onArchive,
  }) {
    return NmBottomSheet.show<void>(
      context,
      heightFactor: 0.78,
      backgroundColor: context.nmColors.surfaceCanvas,
      child: InsightDetailSheet(
        client: client,
        insight: insight,
        onArchive: onArchive,
      ),
    );
  }

  @override
  State<InsightDetailSheet> createState() => _InsightDetailSheetState();
}

class _InsightDetailSheetState extends State<InsightDetailSheet> {
  late final InsightApi _api = InsightApi(widget.client);

  bool _loading = true;
  bool _archiving = false;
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

  Future<void> _handleArchive() async {
    final cb = widget.onArchive;
    if (cb == null || _archiving) return;
    setState(() => _archiving = true);
    try {
      final succeeded = await cb();
      if (succeeded && mounted) {
        Navigator.of(context).maybePop();
      }
    } finally {
      if (mounted) setState(() => _archiving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    final groupName = widget.insight.groupName.isEmpty
        ? '未知群聊'
        : widget.insight.groupName;
    return Column(
      children: [
        NmSheetHeader(
          title: '场景还原',
          subtitle: groupName,
          trailing: widget.onArchive == null
              ? null
              : TextButton.icon(
                  onPressed: _archiving ? null : _handleArchive,
                  icon: Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: _archiving ? c.inkMuted : c.brand,
                  ),
                  label: Text(
                    _archiving ? '处理中…' : '标记处理',
                    style: NmTextStyles.label.copyWith(
                      color: _archiving ? c.inkMuted : c.brand,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    backgroundColor: c.brandSoft,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 34),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                      side: BorderSide(color: c.brandBorder),
                    ),
                  ),
                ),
        ),
        Expanded(child: _body()),
      ],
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

    return SafeArea(
      top: false,
      child: ListView(
        physics: NmScrollPhysics.bouncing,
        padding: const EdgeInsets.all(NmSpace.md),
        children: [
          const Center(
            child: NmBadge(
              label: '原文上下文',
              tone: NmBadgeTone.neutral,
              compact: true,
            ),
          ),
          const SizedBox(height: NmSpace.md),
          for (var i = 0; i < _messages.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: NmSpace.md),
              child: _messageRow(_messages[i]),
            ),
          const SizedBox(height: NmSpace.sm),
        ],
      ),
    );
  }

  Widget _messageRow(Map<String, dynamic> msg) {
    final c = context.nmColors;
    final sender = '${msg['senderName'] ?? msg['senderOpenId'] ?? '群聊成员'}';
    final content = '${msg['content'] ?? msg['fileName'] ?? '[消息]'}';
    final isMe = msg['isMe'] == true;
    final initial = sender.isEmpty ? '群' : sender.substring(0, 1);

    final avatar = Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isMe ? c.brand : c.surfaceSubtle,
        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
        border: isMe ? null : Border.all(color: c.borderHairline),
      ),
      child: Text(
        isMe ? '我' : initial,
        style: NmTextStyles.label.copyWith(
          fontSize: 13,
          color: isMe ? c.inkInverse : c.inkSecondary,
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
              style: NmTextStyles.caption.copyWith(
                fontSize: 11,
                color: c.inkMuted,
              ),
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isMe ? c.brandSoft : c.surfaceCard,
            border: Border.all(color: isMe ? c.brandBorder : c.borderHairline),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(
                isMe ? NmTokens.radiusMd : NmTokens.radiusXs,
              ),
              topRight: Radius.circular(
                isMe ? NmTokens.radiusXs : NmTokens.radiusMd,
              ),
              bottomLeft: const Radius.circular(NmTokens.radiusMd),
              bottomRight: const Radius.circular(NmTokens.radiusMd),
            ),
            boxShadow: NmTokens.shadowSubtle,
          ),
          child: Text(
            content,
            style: NmTextStyles.body.copyWith(
              height: 1.55,
              color: isMe ? c.brandStrong : c.inkPrimary,
            ),
          ),
        ),
      ],
    );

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
