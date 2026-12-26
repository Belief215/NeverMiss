import 'package:flutter/material.dart';

import '../../api/home_api.dart';
import '../../core/nm_client.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_bottom_sheet.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

part 'history_detail_context.dart';

/// 历史记录详情抽屉（M4-2b：纳入 `NmBottomSheet.showDraggable` 统一窗口规范）。
///
/// 支持半屏 56% ↔ 全屏 94% 两段吸附、统一遮罩与左边缘侧滑返回。
class HistoryDetailSheet extends StatefulWidget {
  const HistoryDetailSheet({
    super.key,
    required this.client,
    required this.record,
    this.scrollController,
  });

  final NmClient client;
  final ExtractedItem record;
  final ScrollController? scrollController;

  static Future<void> show(
    BuildContext context, {
    required NmClient client,
    required ExtractedItem record,
  }) {
    return NmBottomSheet.showDraggable<void>(
      context,
      initialChildSize: 0.56,
      minChildSize: 0.56,
      maxChildSize: 0.94,
      snapSizes: const [0.56, 0.94],
      builder: (_, scrollController) => HistoryDetailSheet(
        client: client,
        record: record,
        scrollController: scrollController,
      ),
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

  /// 首次展开才加载；已读过则直接复用，避免重复请求。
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
    final c = context.nmColors;
    final record = widget.record;
    final meta = InsightTypeMeta.of(record.itemType);
    final createdText = formatHistoryTime(record.createdAt);

    return Column(
      children: [
        const NmSheetHeader(title: '记录详情'),
        Expanded(
          child: SafeArea(
            top: false,
            child: ListView(
              controller: widget.scrollController,
              physics: NmScrollPhysics.sheet,
              padding: const EdgeInsets.fromLTRB(
                NmSpace.lg,
                NmSpace.md,
                NmSpace.lg,
                NmSpace.xl,
              ),
              children: [
                // 类型 + 状态
                Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? meta.color.withValues(alpha: 0.18)
                            : meta.background,
                        borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                      ),
                      child: Icon(
                        _typeIcon(record.itemType),
                        size: 15,
                        color: meta.color,
                      ),
                    ),
                    const SizedBox(width: NmSpace.xs),
                    Text(
                      meta.label,
                      style: NmTextStyles.label.copyWith(color: meta.color),
                    ),
                    const Spacer(),
                    if (record.statusDesc.isNotEmpty)
                      NmBadge(
                        label: record.statusDesc,
                        tone: NmBadgeTone.brand,
                        compact: true,
                      ),
                  ],
                ),
                const SizedBox(height: NmSpace.sm),
                Text(
                  record.title.isEmpty ? '未命名记录' : record.title,
                  style: NmTextStyles.pageTitle.copyWith(
                    fontSize: 20,
                    height: 1.4,
                    color: c.inkPrimary,
                  ),
                ),
                const SizedBox(height: NmSpace.sm),
                _sourceLine(
                  Icons.groups_outlined,
                  record.groupName.isEmpty ? '来源群聊未知' : record.groupName,
                ),
                const SizedBox(height: 6),
                _sourceLine(
                  Icons.access_time_rounded,
                  '记录于 ${createdText.isEmpty ? '时间未知' : createdText}',
                ),
                // 优先级 / 截止时间
                if (record.priority.isNotEmpty || record.dueTime != null) ...[
                  const SizedBox(height: NmSpace.md),
                  Container(
                    padding: const EdgeInsets.all(NmSpace.sm),
                    decoration: BoxDecoration(
                      color: c.surfaceSubtle,
                      border: Border.all(color: c.borderHairline),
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
                  const SizedBox(height: NmSpace.lg),
                  Text(
                    '记录内容',
                    style: NmTextStyles.bodyStrong.copyWith(
                      color: c.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: NmSpace.xs),
                  Text(
                    record.content,
                    style: NmTextStyles.body.copyWith(
                      height: 1.75,
                      color: c.inkSecondary,
                    ),
                  ),
                ],
                // AI 判断依据
                if (record.aiReasoning.isNotEmpty) ...[
                  const SizedBox(height: NmSpace.lg),
                  Container(
                    padding: const EdgeInsets.all(NmSpace.md),
                    decoration: BoxDecoration(
                      color: c.brandSoft,
                      border: Border.all(color: c.brandBorder),
                      borderRadius: BorderRadius.circular(NmTokens.radiusLg),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.auto_awesome_outlined,
                              size: 16,
                              color: c.brand,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'AI 判断依据',
                              style: NmTextStyles.label.copyWith(
                                fontSize: 13,
                                color: c.brandStrong,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: NmSpace.xs),
                        Text(
                          record.aiReasoning,
                          style: NmTextStyles.body.copyWith(
                            height: 1.72,
                            color: c.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: NmSpace.sm),
                        // 产品承诺提示：AI 结果需结合原文核实，不得省略。
                        Text(
                          'AI 提取结果，请结合原始消息核实',
                          style: NmTextStyles.caption.copyWith(
                            fontSize: 11.5,
                            color: c.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: NmSpace.lg),
                _contextSection(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _sourceLine(IconData icon, String text) {
    final c = context.nmColors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 14, color: c.inkMuted),
        ),
        const SizedBox(width: NmSpace.xs),
        Expanded(
          child: Text(
            text,
            style: NmTextStyles.caption.copyWith(
              color: c.inkMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _fact(String label, String value) {
    final c = context.nmColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: NmTextStyles.caption.copyWith(color: c.inkMuted),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: NmTextStyles.bodyStrong.copyWith(
            fontSize: 13,
            color: c.inkPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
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
