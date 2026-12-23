import 'package:flutter/material.dart';

import '../../api/home_api.dart';
import '../../core/nm_client.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_tokens.dart';

/// 历史记录详情抽屉。对应 H5 `SummaryHistory.vue` 的详情部分。
///
/// H5 的抽屉规格（与 ChatSheet / ConversationsSheet 统一）：
/// - 半屏 56vh 起手、上拉展开至 94vh、下拉超过 90px 关闭；
/// - 28px 顶部圆角、36×4 拖拽条、顶部「记录详情」标题；
/// - 内容分区：类型+状态 → 标题 → 来源/时间 → 优先级与截止（有则显示）
///   → 记录内容 → AI 判断依据（**带"请结合原始消息核实"提示**）
///   → 原始上下文（**按需加载、可折叠**）。
///
/// 原始上下文的接口与洞察页相同（`/insight/tasks/{id}/context`），
/// 这里复用 `InsightApi.taskContext`。
class HistoryDetailSheet extends StatefulWidget {
  const HistoryDetailSheet({
    super.key,
    required this.client,
    required this.record,
  });

  final NmClient client;
  final ExtractedItem record;

  static Future<void> show(
    BuildContext context, {
    required NmClient client,
    required ExtractedItem record,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x80111827),
      builder: (_) => HistoryDetailSheet(client: client, record: record),
    );
  }

  @override
  State<HistoryDetailSheet> createState() => _HistoryDetailSheetState();
}

class _HistoryDetailSheetState extends State<HistoryDetailSheet> {
  late final InsightApi _api = InsightApi(widget.client);

  bool _contextOpen = false;
  bool _contextLoaded = false;
  bool _contextLoading = false;
  bool _contextError = false;
  List<Map<String, dynamic>> _messages = const [];

  /// H5 `toggleContext`：首次展开才加载；已读过则直接复用，避免重复请求。
  Future<void> _toggleContext() async {
    setState(() => _contextOpen = !_contextOpen);
    if (_contextOpen && !_contextLoaded && !_contextLoading) {
      await _loadContext();
    }
  }

  Future<void> _loadContext() async {
    final id = widget.record.id;
    if (id == null) {
      setState(() {
        _contextLoaded = true;
        _contextError = true;
      });
      return;
    }
    setState(() {
      _contextLoading = true;
      _contextError = false;
    });
    try {
      final raw = await _api.taskContext(id);
      if (!mounted) return;
      setState(() {
        _messages = raw.whereType<Map<String, dynamic>>().toList();
        _contextLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _contextError = true);
    } finally {
      if (mounted) setState(() => _contextLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final meta = InsightTypeMeta.of(record.itemType);

    return DraggableScrollableSheet(
      // H5：半屏 56vh → 全屏 94vh。用可吸附的两段式复刻。
      initialChildSize: 0.56,
      minChildSize: 0.56,
      maxChildSize: 0.94,
      snap: true,
      snapSizes: const [0.56, 0.94],
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: NmTokens.bgCard,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(color: Color(0x26000000), offset: Offset(0, -10), blurRadius: 40),
          ],
        ),
        child: Column(
          children: [
            _dragHandle(),
            _header(),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
                children: [
                  // 类型 + 状态
                  Row(
                    children: [
                      Icon(_typeIcon(record.itemType), size: 16, color: meta.color),
                      const SizedBox(width: 7),
                      Text(
                        meta.label,
                        style: const TextStyle(fontSize: 12, color: NmTokens.textSecondary),
                      ),
                      const Spacer(),
                      if (record.statusDesc.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: NmTokens.indigo50,
                            borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                          ),
                          child: Text(
                            record.statusDesc,
                            style: const TextStyle(fontSize: 11, color: NmTokens.indigo600),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // 标题：H5 用 22px（详情页比列表更大）
                  Text(
                    record.title.isEmpty ? '未命名记录' : record.title,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      height: 1.5,
                      color: NmTokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _sourceLine(Icons.groups_outlined,
                      record.groupName.isEmpty ? '来源群聊未知' : record.groupName),
                  const SizedBox(height: 8),
                  _sourceLine(
                    Icons.access_time,
                    '记录于 ${formatHistoryTime(record.createdAt).isEmpty ? '时间未知' : formatHistoryTime(record.createdAt)}',
                  ),
                  // 优先级 / 截止时间
                  if (record.priority.isNotEmpty || record.dueTime != null) ...[
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: NmTokens.bgSoft,
                        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (record.priority.isNotEmpty)
                            Expanded(
                              child: _fact('优先级', priorityLabelOf(record.priority)),
                            ),
                          if (record.dueTime != null)
                            Expanded(
                              child: _fact('截止时间', formatHistoryTime(record.dueTime)),
                            ),
                        ],
                      ),
                    ),
                  ],
                  // 记录内容
                  if (record.content.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text(
                      '记录内容',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: NmTokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      record.content,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.85,
                        color: NmTokens.textSecondary,
                      ),
                    ),
                  ],
                  // AI 判断依据
                  if (record.aiReasoning.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [NmTokens.indigo50, NmTokens.bgCard],
                        ),
                        border: Border.all(color: NmTokens.purple100),
                        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.auto_awesome_outlined,
                                  size: 16, color: NmTokens.indigo600),
                              SizedBox(width: 6),
                              Text(
                                'AI 判断依据',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: NmTokens.indigo600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            record.aiReasoning,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.85,
                              color: NmTokens.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          // H5 明确提示：AI 结果需结合原文核实。不得省略。
                          const Text(
                            'AI 提取结果，请结合原始消息核实',
                            style: TextStyle(fontSize: 11, color: NmTokens.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  _contextSection(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dragHandle() {
    return SizedBox(
      height: 24,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          width: 36,
          height: 4,
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: NmTokens.borderLight,
            borderRadius: BorderRadius.circular(NmTokens.radiusPill),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: NmTokens.gray100)),
      ),
      child: const Row(
        children: [
          Icon(Icons.history, size: 18, color: NmTokens.indigo600),
          SizedBox(width: 8),
          Text(
            '记录详情',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: NmTokens.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sourceLine(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: NmTokens.gray500),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 12, height: 1.6, color: NmTokens.textMuted),
          ),
        ),
      ],
    );
  }

  Widget _fact(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: NmTokens.textMuted)),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: NmTokens.textPrimary,
          ),
        ),
      ],
    );
  }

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

  static IconData _typeIcon(String itemType) {
    switch (itemType.toUpperCase()) {
      case 'TASK':
        return Icons.check_box_outlined;
      case 'FILE':
        return Icons.insert_drive_file_outlined;
      case 'SCHEDULE':
        return Icons.calendar_today_outlined;
      case 'INSIGHT':
        return Icons.auto_awesome_outlined;
      default:
        return Icons.insert_drive_file_outlined;
    }
  }
}
