import 'package:flutter/material.dart';

import '../../models/nm_models.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_theme.dart';
import '../../ui/nm_tokens.dart';

/// 历史页顶部 Memory Index 概览卡（M4-2b：白底抬升信号卡 + 顶细品牌条）。
///
/// 三个指标保持等宽数字与跳动动画，统计不可用时显示 `—` 而非 0。
class HistoryMemoryCard extends StatelessWidget {
  const HistoryMemoryCard({
    super.key,
    required this.stats,
    required this.unavailable,
    required this.hasFilter,
  });

  final HistoryStats? stats;
  final bool unavailable;
  final bool hasFilter;

  @override
  Widget build(BuildContext context) {
    final c = context.nmColors;
    final showPlaceholder = unavailable || stats == null;

    return Container(
      key: const ValueKey('history-memory-index'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: NmSpace.md),
      decoration: BoxDecoration(
        color: c.surfaceCard,
        borderRadius: BorderRadius.circular(NmTokens.radiusLg),
        border: Border.all(color: c.brandBorder),
        boxShadow: NmTokens.shadowSubtle,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 3,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [c.brand, NmTokens.indigo500],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(NmSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _titleColumn(c)),
                    const SizedBox(width: NmSpace.sm),
                    _countColumn(c, showPlaceholder),
                  ],
                ),
                const SizedBox(height: NmSpace.sm),
                Divider(height: 1, color: c.divider),
                const SizedBox(height: NmSpace.sm),
                Wrap(
                  spacing: NmSpace.lg,
                  runSpacing: NmSpace.xs,
                  children: [
                    _metricChip(
                      c,
                      Icons.insert_drive_file_outlined,
                      showPlaceholder ? '—' : '${stats!.fileCount} 个文件',
                    ),
                    _metricChip(
                      c,
                      Icons.chat_bubble_outline,
                      showPlaceholder ? '—' : '${stats!.messageCount} 条来源消息',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _titleColumn(NmColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: c.brand,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'MEMORY INDEX',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NmTextStyles.micro.copyWith(color: c.brand),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '把重要的事找回来',
          style: NmTextStyles.sectionTitle.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: c.inkPrimary,
          ),
        ),
        const SizedBox(height: NmSpace.xxs),
        Text(
          hasFilter ? '当前筛选范围' : '全部工作记录',
          style: NmTextStyles.caption.copyWith(color: c.inkMuted),
        ),
      ],
    );
  }

  Widget _countColumn(NmColors c, bool showPlaceholder) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (showPlaceholder)
          Text(
            '—',
            style: NmTextStyles.displayMetric.copyWith(
              fontSize: 32,
              color: c.inkPrimary,
            ),
          )
        else
          NmAnimatedNumber(
            value: stats!.recordCount,
            style: NmTextStyles.displayMetric.copyWith(
              fontSize: 32,
              color: c.brand,
            ),
          ),
        const SizedBox(height: 2),
        Text(
          '条记录',
          style: NmTextStyles.caption.copyWith(fontSize: 11, color: c.inkMuted),
        ),
      ],
    );
  }

  Widget _metricChip(NmColors c, IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: c.brand),
        const SizedBox(width: 6),
        Text(
          text,
          style: NmTextStyles.caption.copyWith(
            color: c.inkSecondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
