/// 后端 DTO 映射。字段来源是 Java VO（`com.nevermiss.model.vo`），
/// **不是**从 Vue 模板反推——Vue 里有很多仅用于渲染的派生字段（`timeText`、
/// `iconBgClass` 等），那些属于展示层，不在这里建模。
library;

import 'package:flutter/material.dart';

import '../ui/nm_tokens.dart';

class ExtractedItem {
  const ExtractedItem({
    required this.id,
    required this.title,
    required this.content,
    required this.itemType,
    required this.priority,
    required this.status,
    required this.statusDesc,
    required this.groupName,
    required this.dueTime,
    required this.createdAt,
    required this.done,
    required this.urgent,
    required this.expired,
    required this.importancePercentage,
    required this.aiReasoning,
    required this.fileCount,
    required this.msgCount,
    required this.platformType,
    required this.owners,
    required this.tag,
    required this.taskCreationTime,
    required this.updatedAt,
  });

  final int? id;
  final String title;
  final String content;
  final String itemType;
  final String priority;
  final int? status;
  final String statusDesc;
  final String groupName;
  final DateTime? dueTime;
  final DateTime? createdAt;
  final bool done;
  final bool urgent;
  final bool expired;
  final int? importancePercentage;
  final String aiReasoning;
  final int? fileCount;
  final int? msgCount;

  /// 平台标识（`1`=飞书 / `2`=企微 …）。首页用它显示单字平台角标。
  final String platformType;

  /// 负责人列表。首页取前 3 位显示为首字头像组。
  final List<String> owners;

  /// 标签串（逗号分隔）。洞察页把它拆成多个 tag 展示。
  final String tag;

  final DateTime? taskCreationTime;
  final DateTime? updatedAt;


  factory ExtractedItem.fromJson(Map<String, dynamic> json) {
    return ExtractedItem(
      id: json['id'] is int ? json['id'] as int : int.tryParse('${json['id']}'),
      title: '${json['title'] ?? ''}',
      content: '${json['content'] ?? ''}',
      itemType: '${json['itemType'] ?? ''}',
      priority: '${json['priority'] ?? ''}',
      status: json['status'] is int ? json['status'] as int : null,
      statusDesc: '${json['statusDesc'] ?? ''}',
      groupName: '${json['groupName'] ?? ''}',
      dueTime: _date(json['dueTime']),
      createdAt: _date(json['createdAt']),
      done: json['done'] == true,
      urgent: json['urgent'] == true,
      expired: json['expired'] == true,
      importancePercentage: json['importancePercentage'] is int
          ? json['importancePercentage'] as int
          : null,
      aiReasoning: '${json['aiReasoning'] ?? ''}',
      fileCount: json['fileCount'] is int ? json['fileCount'] as int : null,
      msgCount: json['msgCount'] is int ? json['msgCount'] as int : null,
      platformType: '${json['platformType'] ?? ''}',
      owners: (json['owners'] as List?)?.map((e) => '$e').toList() ?? const [],
      tag: '${json['tag'] ?? ''}',
      taskCreationTime: _date(json['taskCreationTime']),
      updatedAt: _date(json['updatedAt']),
    );
  }

  static DateTime? _date(Object? value) {
    if (value == null) return null;
    return DateTime.tryParse('$value');
  }

  /// 序列化为**接口同名字段**，使缓存与响应同构——读回时直接走 [fromJson]。
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'itemType': itemType,
        // `status` 必须写：fromJson 会读它，漏掉会让往返后变成 null
        // （界面表现为"已处理"等状态语义丢失）。
        'status': status,
        'statusDesc': statusDesc,
        'groupName': groupName,
        // `done` / `urgent` / `expired` 同样被 fromJson 读取，漏掉会让
        // 往返后全部退回默认 false——"已完成"标记会凭空消失。
        'done': done,
        'urgent': urgent,
        'expired': expired,
        'createdAt': createdAt?.toIso8601String(),
        'platformType': platformType,
        'owners': owners,
        'taskCreationTime': taskCreationTime?.toIso8601String(),
        'updatedAt': updatedAt?.toIso8601String(),
        'tag': tag,
        'msgCount': msgCount,
        'fileCount': fileCount,
        'importancePercentage': importancePercentage,
        'aiReasoning': aiReasoning,
        'priority': priority,
        'dueTime': dueTime?.toIso8601String(),
      };
}

/// 文件信息。对应 `FileInfoVO`。
///
/// `id` 刻意用 **String**：后端返回的是字符串形式的大整数 ID
/// （实测 `"2101677517522460674"`），长度已超过 JS 安全整数范围。
/// 用 int 承接会在 Web 端丢精度，而上游契约本就是字符串——不做无谓的数值化。
class FileInfo {
  const FileInfo({
    required this.id,
    required this.name,
    required this.size,
    required this.type,
    required this.groupName,
    required this.uploadTime,
    required this.source,
  });

  final String id;
  final String name;
  final String size;
  final String type;
  final String groupName;
  final String uploadTime;
  final String source;

  factory FileInfo.fromJson(Map<String, dynamic> json) {
    return FileInfo(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      size: '${json['size'] ?? ''}',
      type: '${json['type'] ?? ''}',
      groupName: '${json['groupName'] ?? ''}',
      uploadTime: '${json['uploadTime'] ?? ''}',
      source: '${json['source'] ?? ''}',
    );
  }

  /// 序列化为接口同名字段，使缓存与响应同构。
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'size': size,
        'type': type,
        'groupName': groupName,
        'uploadTime': uploadTime,
        'source': source,
      };
}

class DailySummary {
  const DailySummary({
    required this.summaryDate,
    required this.summaryText,
    required this.status,
    required this.statusText,
    required this.errorMessage,
    required this.today,
    required this.generatedAt,
  });

  final String summaryDate;
  final String summaryText;
  final int? status;
  final String statusText;
  final String errorMessage;
  final bool today;
  final DateTime? generatedAt;

  /// 是否已生成正文。空文本一律视为未生成——不伪造摘要。
  bool get hasText => summaryText.trim().isNotEmpty;

  factory DailySummary.fromJson(Map<String, dynamic> json) {
    return DailySummary(
      summaryDate: '${json['summaryDate'] ?? ''}',
      summaryText: '${json['summaryText'] ?? ''}',
      status: json['status'] is int ? json['status'] as int : null,
      statusText: '${json['statusText'] ?? ''}',
      errorMessage: '${json['errorMessage'] ?? ''}',
      today: json['today'] == true,
      generatedAt:
          json['generatedAt'] == null ? null : DateTime.tryParse('${json['generatedAt']}'),
    );
  }

  /// 序列化为接口同名字段，使缓存与响应同构。
  Map<String, dynamic> toJson() => {
        'summaryDate': summaryDate,
        'summaryText': summaryText,
        'status': status,
        'statusText': statusText,
        'errorMessage': errorMessage,
        'today': today,
        'generatedAt': generatedAt?.toIso8601String(),
      };
}

/// 分页信封：`{ rows, total, pageIndex, pageSize, pages }`。
class PageDto<T> {
  const PageDto({
    required this.rows,
    required this.total,
    required this.pageIndex,
    required this.pageSize,
    required this.pages,
  });

  final List<T> rows;
  final int total;
  final int pageIndex;
  final int pageSize;
  final int pages;

  factory PageDto.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) mapRow,
  ) {
    final rawRows = json['rows'];
    final rows = <T>[];
    if (rawRows is List) {
      for (final row in rawRows) {
        if (row is Map<String, dynamic>) rows.add(mapRow(row));
      }
    }
    return PageDto<T>(
      rows: rows,
      total: _int(json['total']),
      pageIndex: _int(json['pageIndex']),
      pageSize: _int(json['pageSize']),
      pages: _int(json['pages']),
    );
  }

  static int _int(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
}

/// 洞察统计。真实字段名来自 `GET /insight/stats` 实测：
/// `{ todayInsightCount, highPriorityCount, processedMessageCount }`。
class InsightStats {
  const InsightStats({
    required this.insights,
    required this.highPriority,
    required this.analyzed,
  });

  final int insights;
  final int highPriority;
  final int analyzed;

  /// 三个值必须都是非负整数，且高优先级数不大于总数；
  /// 否则视为非法，调用方应进错误态而非显示 0。
  static InsightStats? tryParse(Map<String, dynamic> json) {
    final a = json['todayInsightCount'];
    final b = json['highPriorityCount'];
    final c = json['processedMessageCount'];
    if (a is! int || b is! int || c is! int) return null;
    if (a < 0 || b < 0 || c < 0) return null;
    if (b > a) return null;
    return InsightStats(insights: a, highPriority: b, analyzed: c);
  }

  /// 序列化为**接口同名字段**，使缓存与响应同构，读回时直接走 [tryParse]。
  Map<String, dynamic> toJson() => {
        'todayInsightCount': insights,
        'highPriorityCount': highPriority,
        'processedMessageCount': analyzed,
      };
}

/// 历史统计：`{ recordCount, fileCount, groupCount, messageCount }`。
class HistoryStats {
  const HistoryStats({
    required this.recordCount,
    required this.fileCount,
    required this.groupCount,
    required this.messageCount,
  });

  final int recordCount;
  final int fileCount;
  final int groupCount;
  final int messageCount;

  static HistoryStats? tryParse(Map<String, dynamic> json) {
    final values = [
      json['recordCount'],
      json['fileCount'],
      json['groupCount'],
      json['messageCount'],
    ];
    if (values.any((v) => v is! int || v < 0)) return null;
    // 上面已确认四个字段都是非负 int，直接按 int 读取。
    final rc = json['recordCount'] as int;
    final fc = json['fileCount'] as int;
    final gc = json['groupCount'] as int;
    final mc = json['messageCount'] as int;
    return HistoryStats(
      recordCount: rc,
      fileCount: fc,
      groupCount: gc,
      messageCount: mc,
    );
  }

  /// 序列化为接口同名字段，使缓存与响应同构。
  Map<String, dynamic> toJson() => {
        'recordCount': recordCount,
        'fileCount': fileCount,
        'groupCount': groupCount,
        'messageCount': messageCount,
      };
}

// =============================================================================
// 首页专用视图模型
//
// 这些是**展示层派生数据**，从后端 VO 计算得到，不是后端字段。放在模型层
// 而非 widget 内，是因为计算规则（优先级分档、时间文案、相对时间）有明确
// 业务含义，应当可被单独测试，而不是埋在 build 里。
// =============================================================================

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
/// 企微→「企」/绿，其余→「群」/紫。
({String label, String text}) platformVisualOf(Object? platformType) {
  final n = '${platformType ?? ''}'.toLowerCase();
  if (n == '1' || n.contains('feishu') || n.contains('飞书')) {
    return (label: '飞', text: 'blue');
  }
  if (n == '2' || n.contains('wechat') || n.contains('企微')) {
    return (label: '企', text: 'green');
  }
  return (label: '群', text: 'purple');
}

// =============================================================================
// 历史页展示辅助。对应 H5 `SummaryHistory/presentation.ts`。
//
// 抽到模型层而非放在 widget 内：类型元信息（标签/图标/颜色）与优先级文案是
// 页面内多处复用的映射规则，且有明确业务含义，应当可被单独测试。
// =============================================================================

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

// =============================================================================
// 群聊来源的平台配置。对应 H5 `constants/platformConfig.js` 的 `PLATFORM_CONFIG`。
//
// 抽到模型层的理由：平台→名称/渐变/徽章色是**跨组件复用的映射规则**
// （群组卡、平台分布、授权面板都用），且有明确业务含义，应可单独测试。
// =============================================================================

/// 一个平台的展示配置。
class PlatformConfig {
  const PlatformConfig({
    required this.key,
    required this.name,
    required this.icon,
    required this.gradientStart,
    required this.gradientEnd,
    required this.tagColor,
    required this.badgeBackground,
    required this.badgeBorder,
  });

  /// 归一化后的键（Feishu / Discover / Slack / Telegram / GitHub）。
  final String key;
  final String name;
  final IconData icon;

  /// 图标块的渐变（H5 用 `linear-gradient(135deg, start, end)`）。
  final Color gradientStart;
  final Color gradientEnd;

  /// 分布条与徽章的主色。
  final Color tagColor;
  final Color badgeBackground;
  final Color badgeBorder;

  List<Color> get gradient => [gradientStart, gradientEnd];
}

/// 平台配置表。数值逐项对齐 H5 的 `PLATFORM_CONFIG`。
///
/// **刻意保留 H5 的十六进制值**而不是换成主题 token：这些是**平台品牌色**
/// （飞书蓝、Slack 紫、GitHub 深灰…），编码的是"这是哪个平台"，
/// 不属于设计系统的色阶，换成 token 反而会失去品牌辨识度。
abstract final class PlatformConfigs {
  static const feishu = PlatformConfig(
    key: 'Feishu',
    name: '飞书',
    icon: Icons.send_outlined,
    gradientStart: Color(0xFF1890FF),
    gradientEnd: Color(0xFF096DD9),
    tagColor: Color(0xFF1890FF),
    badgeBackground: Color(0xFF1890FF),
    badgeBorder: Color(0xFF40A9FF),
  );

  static const discover = PlatformConfig(
    key: 'Discover',
    name: 'Discover',
    icon: Icons.explore_outlined,
    gradientStart: Color(0xFFF59E0B),
    gradientEnd: Color(0xFFD97706),
    tagColor: Color(0xFFF59E0B),
    badgeBackground: Color(0xFFF59E0B),
    badgeBorder: Color(0xFFFCD34D),
  );

  static const slack = PlatformConfig(
    key: 'Slack',
    name: 'Slack',
    icon: Icons.tag,
    gradientStart: Color(0xFF611F69),
    gradientEnd: Color(0xFF7C3AED),
    tagColor: Color(0xFF7C3AED),
    badgeBackground: Color(0xFF611F69),
    badgeBorder: Color(0xFF9333EA),
  );

  static const telegram = PlatformConfig(
    key: 'Telegram',
    name: 'Telegram',
    icon: Icons.send,
    gradientStart: Color(0xFF0088CC),
    gradientEnd: Color(0xFF0096D6),
    tagColor: Color(0xFF0088CC),
    badgeBackground: Color(0xFF0088CC),
    badgeBorder: Color(0xFF00A8E8),
  );

  static const gitHub = PlatformConfig(
    key: 'GitHub',
    name: 'GitHub',
    icon: Icons.code,
    gradientStart: Color(0xFF1F2937),
    gradientEnd: Color(0xFF374151),
    tagColor: Color(0xFF1F2937),
    badgeBackground: Color(0xFF1F2937),
    badgeBorder: Color(0xFF4B5563),
  );

  /// 展示顺序。H5 的 `platformDistribution` 按 `PLATFORM_CONFIG` 的键顺序遍历，
  /// 再按数量倒序排列；这里保留同一份基准顺序。
  static const all = [feishu, discover, slack, telegram, gitHub];
}

/// 按平台标识取配置。对齐 H5 `normalizedPlatformType`：
/// **大小写不敏感的子串匹配**，未命中回退 `Discover`。
PlatformConfig platformConfigOf(Object? platformType) {
  final raw = '${platformType ?? ''}'.toLowerCase();
  if (raw.contains('feishu') || raw.contains('飞书')) return PlatformConfigs.feishu;
  if (raw.contains('discover')) return PlatformConfigs.discover;
  if (raw.contains('slack')) return PlatformConfigs.slack;
  if (raw.contains('telegram')) return PlatformConfigs.telegram;
  if (raw.contains('github')) return PlatformConfigs.gitHub;
  // H5 回退到 Discover（不是 null）——界面上总要有可显示的标识。
  return PlatformConfigs.discover;
}
