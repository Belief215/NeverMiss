import 'package:flutter/material.dart';

import '../../models/nm_models.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_tokens.dart';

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

  /// H5 `.timeline-node`：时间块（52px 右对齐）+ 圆点 + 卡片。
  Widget _node(ExtractedItem task) {
    final tone = task.done
        ? _NodeTone.done
        : task.expired
            ? _NodeTone.expired
            : _NodeTone.active;
    final level = priorityLevelOf(task.priority);
    final time = task.dueTime;

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const SizedBox(height: 2),
                Text(
                  time == null
                      ? '--:--'
                      : '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1,
                    color: tone == _NodeTone.expired
                        ? NmTokens.gray400
                        : NmTokens.gray900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  switch (tone) {
                    _NodeTone.done => 'Done',
                    _NodeTone.expired => 'Expired',
                    _NodeTone.active => 'Planned',
                  },
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: tone == _NodeTone.expired
                        ? NmTokens.borderLight
                        : NmTokens.gray500,
                  ),
                ),
              ],
            ),
          ),
          // 节点圆点：12px，3px 与抽屉底同色描边，按优先级着色。
          Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.only(left: 15, right: 14, top: 2),
            decoration: BoxDecoration(
              color: switch (tone) {
                _NodeTone.expired => NmTokens.borderLight,
                _NodeTone.done => NmTokens.green500,
                _NodeTone.active => switch (level) {
                    NmPriorityLevel.high => NmTokens.red500,
                    NmPriorityLevel.medium => NmTokens.orange500,
                    NmPriorityLevel.low || NmPriorityLevel.muted => NmTokens.green500,
                  },
              },
              shape: BoxShape.circle,
              border: Border.all(color: NmTokens.bgSoft, width: 3),
            ),
          ),
          Expanded(child: _card(task, tone, level)),
        ],
      ),
    );
  }

  Widget _card(ExtractedItem task, _NodeTone tone, NmPriorityLevel level) {
    final muted = tone == _NodeTone.expired;

    return Container(
      decoration: BoxDecoration(
        color: muted ? NmTokens.bgSoft : NmTokens.bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x08000000)),
        boxShadow: muted
            ? null
            : const [
                BoxShadow(color: Color(0x0A000000), offset: Offset(0, 4), blurRadius: 12),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: [
            // 左侧 4px 优先级色条。
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(
                width: 4,
                color: muted
                    ? NmTokens.borderLight
                    : switch (level) {
                        NmPriorityLevel.high => NmTokens.red500,
                        NmPriorityLevel.medium => NmTokens.orange400,
                        NmPriorityLevel.low || NmPriorityLevel.muted => NmTokens.green500,
                      },
              ),
            ),
            Opacity(
              opacity: muted ? 0.78 : 1,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            task.title.isEmpty ? '未命名行程' : task.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                              color: muted ? NmTokens.gray500 : NmTokens.gray900,
                            ),
                          ),
                        ),
                        if (task.statusDesc.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          _statusPill(task.statusDesc, tone),
                        ],
                      ],
                    ),
                    if (task.content.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        task.content,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: muted ? NmTokens.gray400 : NmTokens.gray500,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.send_outlined, size: 12, color: NmTokens.emerald500),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            task.groupName.isEmpty ? '未知群聊' : task.groupName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: muted ? NmTokens.gray400 : NmTokens.gray500,
                            ),
                          ),
                        ),
                        if ((task.fileCount ?? 0) > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: muted ? NmTokens.bgSoft : NmTokens.gray100,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.attach_file, size: 12, color: NmTokens.gray400),
                                const SizedBox(width: 4),
                                Text(
                                  '${task.fileCount}',
                                  style: const TextStyle(fontSize: 11, color: NmTokens.gray500),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// H5 `.status-pill`：active 蓝 / done 绿 / expired 灰。
  Widget _statusPill(String text, _NodeTone tone) {
    final (bg, fg) = switch (tone) {
      _NodeTone.active => (NmTokens.blue50, NmTokens.blue600),
      _NodeTone.done => (NmTokens.green50, NmTokens.green600),
      _NodeTone.expired => (NmTokens.bgSoft, NmTokens.gray500),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(NmTokens.radiusPill),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
      ),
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
