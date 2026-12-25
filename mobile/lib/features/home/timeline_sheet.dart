import 'package:flutter/material.dart';

import '../../models/nm_models.dart';
import '../../ui/nm_bottom_sheet.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

part 'timeline_node_card.dart';

/// 日程时间线抽屉（M4-2a：接入统一 `NmBottomSheet.showDraggable` 窗口与侧滑返回规范）。
///
/// 保持既有的两段吸附（65% ↔ 92%）与业务展示规则（时间节点 + 状态药丸 + 同步日历提示），
/// 视觉按 M4-1 克制工作台收敛：中性时间轴轨道 + 语义圆点 + 纯白发丝边节点卡。
class TimelineSheet extends StatefulWidget {
  const TimelineSheet({
    super.key,
    required this.dateDisplay,
    required this.tasks,
    required this.scrollController,
  });

  final String dateDisplay;
  final List<ExtractedItem> tasks;
  final ScrollController scrollController;

  static Future<void> show(
    BuildContext context, {
    required String dateDisplay,
    required List<ExtractedItem> tasks,
  }) {
    return NmBottomSheet.showDraggable<void>(
      context,
      initialChildSize: 0.65,
      minChildSize: 0.65,
      maxChildSize: 0.92,
      backgroundColor: context.nmColors.surfaceCanvas,
      builder: (_, scrollController) => TimelineSheet(
        dateDisplay: dateDisplay,
        tasks: tasks,
        scrollController: scrollController,
      ),
    );
  }

  @override
  State<TimelineSheet> createState() => _TimelineSheetState();
}

class _TimelineSheetState extends State<TimelineSheet> {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _header(),
        Expanded(child: _timeline(widget.scrollController)),
      ],
    );
  }

  Widget _header() {
    final c = context.nmColors;
    return NmSheetHeader(
      title: widget.dateDisplay,
      subtitle: '今天共有 ${widget.tasks.length} 项行程',
      trailing: widget.tasks.isEmpty
          ? null
          : NmPressable(
              soft: true,
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已同步至系统日历')),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: c.brandSoft,
                  borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                  border: Border.all(color: c.brandBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.sync_rounded, size: 14, color: c.brand),
                    const SizedBox(width: 4),
                    Text(
                      '同步日历',
                      style: NmTextStyles.label.copyWith(color: c.brand),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _timeline(ScrollController controller) {
    final c = context.nmColors;
    if (widget.tasks.isEmpty) {
      return SafeArea(
        top: false,
        child: ListView(
          controller: controller,
          physics: NmScrollPhysics.bouncing,
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 32),
          children: const [
            NmStateView.empty(
              icon: Icons.event_available_outlined,
              title: '太棒了，这天没有待办任务',
              description: '群聊中出现该日期的截止或会议安排时会自动汇入时间线。',
            ),
          ],
        ),
      );
    }

    return SafeArea(
      top: false,
      child: ListView(
        controller: controller,
        physics: NmScrollPhysics.bouncing,
        padding: const EdgeInsets.fromLTRB(NmSpace.md, NmSpace.md, NmSpace.md, NmSpace.xl),
        children: [
          Stack(
            children: [
              // 克制中性时间轴轨道（替代旧版五色彩虹渐变柱）
              Positioned(
                left: 60,
                top: 14,
                bottom: 24,
                child: Container(
                  width: 2,
                  decoration: BoxDecoration(
                    color: c.borderStrong,
                    borderRadius: BorderRadius.circular(NmTokens.radiusPill),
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
      ),
    );
  }

  Widget _endNode() {
    final c = context.nmColors;
    return Padding(
      padding: const EdgeInsets.only(left: 56, bottom: NmSpace.md),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(right: 15),
            decoration: BoxDecoration(
              color: c.borderStrong,
              shape: BoxShape.circle,
              border: Border.all(color: c.surfaceCanvas, width: 2),
            ),
          ),
          Text(
            '行程结束',
            style: NmTextStyles.caption.copyWith(color: c.inkPlaceholder),
          ),
        ],
      ),
    );
  }
}

enum _NodeTone { active, done, expired }
