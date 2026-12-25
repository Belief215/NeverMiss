/// 首页与历史页的展示层派生计算（优先级分档、相对时间、类型元信息与时间格式）。
library;

import 'package:flutter/material.dart';

import '../ui/nm_tokens.dart';

/// 任务优先级分档。H5 用 `P0/P1 → high`、`P2 → medium`、其余 `low`。
enum NmPriorityLevel { high, medium, low, muted }

NmPriorityLevel priorityLevelOf(String priority, {bool allDone = false}) {
  if (allDone) return NmPriorityLevel.muted;
  if (priority == 'P0' || priority == 'P1') return NmPriorityLevel.high;
  if (priority == 'P2') return NmPriorityLevel.medium;
  return NmPriorityLevel.low;
}

/// 相对时间文案。对应 H5 `getRelativeUploadTime`。
///
/// 边界与 H5 一致：<1 分钟「刚刚」、<60 分钟「N分钟前」、<24 小时「N小时前」、
/// 1 天「昨天」、<7 天「N天前」、否则「M-D」。
/// 解析失败或时间在未来时**返回原串**，不猜。
String relativeUploadTime(String uploadTime, {DateTime? now}) {
  if (uploadTime.isEmpty) return '';
  final normalized = uploadTime.replaceFirst(' ', 'T');
  final target = DateTime.tryParse(normalized);
  if (target == null) return uploadTime;

  final current = now ?? DateTime.now();
  final diff = current.difference(target);
  if (diff.isNegative) return uploadTime;

  final minutes = diff.inMinutes;
  if (minutes < 1) return '刚刚';
  if (minutes < 60) return '$minutes分钟前';
  final hours = diff.inHours;
  if (hours < 24) return '$hours小时前';
  final days = diff.inDays;
  if (days == 1) return '昨天';
  if (days < 7) return '$days天前';
  return '${target.month}-${target.day}';
}

/// 平台标识。对应 H5 `getPlatformVisual`：飞书→「飞」/蓝，
/// 企微→「企」/绿，Webhook→「W」/青，其余→「群」/紫。
({String label, String text}) platformVisualOf(Object? platformType) {
  final n = '${platformType ?? ''}'.toLowerCase();
  if (n == '1' || n.contains('feishu') || n.contains('飞书')) {
    return (label: '飞', text: 'blue');
  }
  if (n == '2' || n.contains('wechat') || n.contains('企微')) {
    return (label: '企', text: 'green');
  }
  if (n == '3' || n.contains('webhook')) {
    return (label: 'W', text: 'teal');
  }
  return (label: '群', text: 'purple');
}

/// 记录类型元信息：标签 + 语义色。
///
/// 颜色**刻意保留字面色阶**：H5 的 `presentation.ts` 里这些是按类型硬编码的
/// 语义色（任务蓝 / 文件紫 / 日程绿 / 洞察靛），它们编码"类别"而非"层级"，
/// 因此不能收敛成单一主题色——否则四种类型会撞色。
class InsightTypeMeta {
  const InsightTypeMeta({
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  /// 未知类型回退为「记录」+ 中性灰。
  static const InsightTypeMeta fallback = InsightTypeMeta(
    label: '记录',
    color: NmTokens.gray500,
    background: NmTokens.gray100,
  );

  static InsightTypeMeta of(String? type) {
    switch ((type ?? '').toUpperCase()) {
      case 'TASK':
        return const InsightTypeMeta(
          label: '任务',
          color: NmTokens.blue600,
          background: NmTokens.blue50,
        );
      case 'FILE':
        return const InsightTypeMeta(
          label: '文件',
          color: NmTokens.purple600,
          background: NmTokens.purple50,
        );
      case 'SCHEDULE':
        return const InsightTypeMeta(
          label: '日程',
          color: NmTokens.green600,
          background: NmTokens.green50,
        );
      case 'INSIGHT':
        return const InsightTypeMeta(
          label: '洞察',
          color: NmTokens.indigo600,
          background: NmTokens.indigo50,
        );
      default:
        return fallback;
    }
  }
}

/// 优先级文案。对应 H5 `priorityLabel`：HIGH/MEDIUM/LOW → 中文，其余原样。
String priorityLabelOf(String priority) {
  switch (priority) {
    case 'HIGH':
      return '高优先级';
    case 'MEDIUM':
      return '中优先级';
    case 'LOW':
      return '低优先级';
    default:
      return priority;
  }
}

/// 时间格式化。对应 H5 `formatTime`：`YYYY-MM-DDTHH:mm:ss` → `YYYY-MM-DD HH:mm`。
String formatHistoryTime(DateTime? value) {
  if (value == null) return '';
  final y = value.year.toString().padLeft(4, '0');
  final mo = value.month.toString().padLeft(2, '0');
  final d = value.day.toString().padLeft(2, '0');
  final h = value.hour.toString().padLeft(2, '0');
  final mi = value.minute.toString().padLeft(2, '0');
  return '$y-$mo-$d $h:$mi';
}
