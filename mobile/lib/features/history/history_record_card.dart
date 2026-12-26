import 'package:flutter/material.dart';

import '../../models/nm_models.dart';
import '../../ui/nm_theme.dart';
import '../../ui/nm_tokens.dart';

/// 历史记录条目（保持扁平列表行规范：透明底、无圆角、无阴影、仅底部分隔线）。
///
/// `compact` 用于「看回顾」模式：隐藏预览、时间只显示 `HH:mm`。
class HistoryRecordCard extends StatelessWidget {
  const HistoryRecordCard({
    super.key,
    required this.record,
    this.compact = false,
    this.onTap,
  });

  final ExtractedItem record;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    final meta = InsightTypeMeta.of(record.itemType);
    // 状态只在任务与日程上显示（文件/洞察没有"处理状态"语义）。
    final showStatus = record.statusDesc.isNotEmpty &&
        (record.itemType == 'TASK' || record.itemType == 'SCHEDULE');

    final timeText = formatHistoryTime(record.createdAt);
    final displayTime = compact
        ? (timeText.length >= 16 ? timeText.substring(11, 16) : timeText)
        : (timeText.length >= 10 ? timeText.substring(0, 10) : timeText);

    // 扁平条目：无色底、无圆角、无阴影，仅保留底部分隔线（由 history_record_flat_test 守门）。
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: NmSpace.md),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.divider)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? meta.color.withValues(alpha: 0.18)
                      : meta.background,
                  borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                ),
                child: Icon(_iconFor(record.itemType), size: 19, color: meta.color),
              ),
              const SizedBox(width: NmSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          meta.label,
                          style: NmTextStyles.label.copyWith(
                            fontSize: 11.5,
                            color: meta.color,
                          ),
                        ),
                        if (showStatus) ...[
                          const SizedBox(width: NmSpace.xs),
                          Container(
                            padding: const EdgeInsets.only(left: NmSpace.xs),
                            decoration: BoxDecoration(
                              border: Border(
                                left: BorderSide(color: c.borderHairline),
                              ),
                            ),
                            child: Text(
                              record.statusDesc,
                              style: NmTextStyles.caption.copyWith(
                                fontSize: 11.5,
                                color: c.inkMuted,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: NmSpace.xxs),
                    Text(
                      record.title.isEmpty ? '未命名记录' : record.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: NmTextStyles.cardTitle.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                    if (record.content.isNotEmpty && !compact) ...[
                      const SizedBox(height: NmSpace.xxs),
                      Text(
                        record.content,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NmTextStyles.body.copyWith(
                          fontSize: 13,
                          height: 1.55,
                          color: c.inkSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: NmSpace.xs),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            record.groupName.isEmpty ? '未知群聊' : record.groupName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NmTextStyles.caption.copyWith(
                              fontSize: 11.5,
                              color: c.inkMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          displayTime,
                          style: NmTextStyles.caption.copyWith(
                            fontSize: 11.5,
                            color: c.inkMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (MediaQuery.sizeOf(context).width > 360) ...[
                const SizedBox(width: NmSpace.xs),
                Padding(
                  padding: const EdgeInsets.only(top: NmSpace.xs),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: c.inkPlaceholder,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static IconData _iconFor(String itemType) {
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

/// 骨架屏卡片。
class HistorySkeletonCard extends StatelessWidget {
  const HistorySkeletonCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return Container(
      padding: const EdgeInsets.all(NmSpace.md),
      decoration: BoxDecoration(
        color: c.surfaceCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        border: Border.all(color: c.borderHairline),
      ),
      child: child,
    );
  }
}

/// 骨架条。宽度用 [widthFactor] 表示占父级宽度的比例。
class HistorySkeletonBar extends StatelessWidget {
  const HistorySkeletonBar({
    super.key,
    required this.height,
    this.widthFactor = 1,
    this.marginTop = 0,
  });

  final double height;
  final double widthFactor;
  final double marginTop;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    return FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor,
      child: Container(
        height: height,
        margin: EdgeInsets.only(top: marginTop),
        decoration: BoxDecoration(
          color: c.surfaceSubtle,
          borderRadius: BorderRadius.circular(6),
        ),
      ),
    );
  }
}
