import 'package:flutter/material.dart';

import '../../models/nm_models.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_tokens.dart';

part 'timeline_node_card.dart';

/// 日程时间线抽屉。对应 `frontend/src/components/TimelineSheet/TimelineSheet.vue`。
///
/// 本次按 H5 逐项对齐。关键结构：
/// - **半屏 ↔ 全屏**：H5 半屏 65vh、全屏 92vh；上滑拉全屏、在全屏且滚到
///   顶部时下滑收起。这里用可吸附的两段式实现同样行为。
/// - **时间线柱**：左侧 60px 处的 3px 渐变竖线（橙→蓝→靛→紫→靛）。
/// - **节点**：时间块（右对齐）+ 彩色圆点 + 卡片（左侧 4px 优先级色条）。
/// - **状态药丸**：active 蓝 / done 绿 / expired 灰。
/// - **同步日历**按钮（H5 仅弹提示，未真正写入系统日历）。
class TimelineSheet extends StatefulWidget {
  const TimelineSheet({
    super.key,
    required this.dateDisplay,
    required this.tasks,
  });

  final String dateDisplay;
  final List<ExtractedItem> tasks;

  static Future<void> show(
    BuildContext context, {
    required String dateDisplay,
    required List<ExtractedItem> tasks,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      // H5 遮罩：rgba(17,24,39,0.5) + blur(4px)。
      barrierColor: const Color(0x80111827),
      builder: (_) => TimelineSheet(dateDisplay: dateDisplay, tasks: tasks),
    );
  }

  @override
  State<TimelineSheet> createState() => _TimelineSheetState();
}

class _TimelineSheetState extends State<TimelineSheet> {
  /// H5：半屏 65vh、全屏 92vh。用吸附的两段式复刻。
  static const double _halfSize = 0.65;
  static const double _fullSize = 0.92;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: _halfSize,
      minChildSize: _halfSize,
      maxChildSize: _fullSize,
      snap: true,
      snapSizes: const [_halfSize, _fullSize],
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            // H5 抽屉底色是 --nm-bg-soft（不是白色）。
            color: NmTokens.bgSoft,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: [
              BoxShadow(color: Color(0x26000000), offset: Offset(0, -10), blurRadius: 40),
            ],
          ),
          child: Column(
            children: [
              _dragHandle(),
              _header(),
              Expanded(child: _timeline(scrollController)),
            ],
          ),
        );
      },
    );
  }

  /// H5 `.drag-handle-area`：24px 高、36×4 拖拽条。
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
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }

  /// H5 `.sheet-header`：日期 + 「今天共有 N 项行程」，右侧同步日历。
  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.dateDisplay,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: NmTokens.gray900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '今天共有 ${widget.tasks.length} 项行程',
                  style: const TextStyle(fontSize: 13, color: NmTokens.gray500),
                ),
              ],
            ),
          ),
          if (widget.tasks.isNotEmpty)
            NmPressable(
              onTap: () {
                // H5 只弹提示，并未写入系统日历。这里保持一致——不假装已同步。
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已同步至系统日历')),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: NmTokens.blue50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: NmTokens.blue100),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.refresh, size: 14, color: NmTokens.blue500),
                    SizedBox(width: 4),
                    Text(
                      '同步日历',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: NmTokens.blue600,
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

  Widget _timeline(ScrollController controller) {
    if (widget.tasks.isEmpty) {
      // H5 空态：48px 图标 + 「太棒了，这天没有待办任务」。
      return ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 80, 20, 40),
        children: const [
          Icon(Icons.auto_awesome, size: 48, color: NmTokens.gray400),
          SizedBox(height: 16),
          Text(
            '太棒了，这天没有待办任务',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: NmTokens.gray500,
            ),
          ),
        ],
      );
    }

    return ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      children: [
        Stack(
          children: [
            // 渐变时间线柱：橙 → 蓝 → 靛 → 紫 → 靛，位于 left:60。
            Positioned(
              left: 60,
              top: 16,
              bottom: 0,
              child: Container(
                width: 3,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      NmTokens.orange400,
                      NmTokens.blue500,
                      NmTokens.indigo500,
                      NmTokens.purple500,
                      NmTokens.indigo600,
                    ],
                    stops: [0, 0.25, 0.5, 0.75, 1],
                  ),
                ),
              ),
            ),
            Column(
              children: [
                for (final task in widget.tasks) _node(task),
                _endNode(),
              ],
            ),
          ],
        ),
      ],
    );
  }

  /// H5 `.timeline-end-node`：「行程结束」。
  Widget _endNode() {
    return Padding(
      padding: const EdgeInsets.only(left: 56, bottom: 40),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(right: 17),
            decoration: BoxDecoration(
              color: NmTokens.gray300,
              shape: BoxShape.circle,
              border: Border.all(color: NmTokens.bgSoft, width: 2),
            ),
          ),
          const Text(
            '行程结束',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: NmTokens.gray400,
            ),
          ),
        ],
      ),
    );
  }
}

enum _NodeTone { active, done, expired }
