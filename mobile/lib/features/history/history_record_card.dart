import 'package:flutter/material.dart';

import '../../models/nm_models.dart';
import '../../ui/nm_tokens.dart';

/// 历史记录条目。对应 H5 `HistoryRecord.vue`。
///
/// **样式取自全局覆盖，不是组件内定义**：`workspace.scss` 的
/// `.history-theme .record` 把组件里的白底圆角卡片改成了**扁平条目**：
/// ```
/// padding: 18px 0; border: 0; border-bottom: 1px solid divider;
/// border-radius: 0; background: transparent; box-shadow: none;
/// ```
/// 同时 `.result-list { gap: 0 }`、预览改为 **1 行**、meta 上间距 `8px`。
/// 因此这里**不做卡片**——没有底色、没有圆角、没有阴影，只有下分隔线。
/// （H5 存在组件内样式被全局覆盖的情况，迁移时必须按最终生效值实现。）
///
/// 结构（逐项对齐 H5）：
/// - 左侧 38×38 圆角图标块，底色/图标色由类型决定（任务蓝 / 文件紫 / 日程绿 / 洞察靛）；
/// - 正文：类型标签 + 状态（**仅 TASK/SCHEDULE 显示**）、标题（最多 2 行）、
///   内容预览（**非 compact 时才显示，1 行**）、底部群聊 + 时间；
/// - 右侧箭头（窄屏隐藏）。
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
    final meta = InsightTypeMeta.of(record.itemType);
    // H5：状态只在任务与日程上显示（文件/洞察没有"处理状态"语义）。
    final showStatus = record.statusDesc.isNotEmpty &&
        (record.itemType == 'TASK' || record.itemType == 'SCHEDULE');

    final timeText = formatHistoryTime(record.createdAt);
    // H5：compact 取 `slice(11)` 即 HH:mm；否则取 `slice(0,10)` 即日期。
    final displayTime = compact
        ? (timeText.length >= 16 ? timeText.substring(11, 16) : timeText)
        : (timeText.length >= 10 ? timeText.substring(0, 10) : timeText);

    // 扁平条目：无色底、无圆角、无阴影，仅下分隔线（见类注释）。
    // 用 Material + InkWell 保留涟漪反馈——H5 的 `:active` 是整条染上
    // indigo-50，涟漪是 Flutter 上的等价表达。
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: NmTokens.divider)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // H5 `.record-icon`：38×38、md 圆角、按类型着色。
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: meta.background,
                  borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                ),
                child: Icon(_iconFor(record.itemType), size: 20, color: meta.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          meta.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: meta.color,
                          ),
                        ),
                        if (showStatus) ...[
                          const SizedBox(width: 8),
                          // H5 `.record-status`：左侧细分隔线。
                          Container(
                            padding: const EdgeInsets.only(left: 8),
                            decoration: const BoxDecoration(
                              border: Border(left: BorderSide(color: NmTokens.borderLight)),
                            ),
                            child: Text(
                              record.statusDesc,
                              style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      record.title.isEmpty ? '未命名记录' : record.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        height: 1.5,
                        color: NmTokens.textPrimary,
                      ),
                    ),
                    if (record.content.isNotEmpty && !compact) ...[
                      const SizedBox(height: 6),
                      Text(
                        record.content,
                        // H5 `.history-theme .record-preview { line-clamp: 1 }`
                        // ——历史页把通用组件的 2 行改成 1 行。
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.7,
                          color: NmTokens.textSecondary,
                        ),
                      ),
                    ],
                    // H5 `.history-theme .record-meta { margin-top: 8px }`（通用为 12px）。
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            record.groupName.isEmpty ? '未知群聊' : record.groupName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          displayTime,
                          style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // H5：窄屏隐藏箭头（`@media (max-width: 360px)`）。
              if (MediaQuery.sizeOf(context).width > 360) ...[
                const SizedBox(width: 8),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Icon(Icons.chevron_right, size: 16, color: NmTokens.gray400),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// H5 `presentation.ts` 的图标映射（`check-square` / `file` / `calendar` / `insights`）。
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

/// 骨架屏卡片。对应 H5 `.skeleton-card`。
///
/// 加载中显示 3 张占位卡，避免"白屏 → 内容突现"的跳变。
/// 脉冲用 `NmPulseBreath`（H5 `history-pulse` 1.4s 的等价实现）。
class HistorySkeletonCard extends StatelessWidget {
  const HistorySkeletonCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: NmTokens.bgCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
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
    return FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor,
      child: Container(
        height: height,
        margin: EdgeInsets.only(top: marginTop),
        decoration: BoxDecoration(
          color: NmTokens.gray100,
          borderRadius: BorderRadius.circular(6),
        ),
      ),
    );
  }
}
