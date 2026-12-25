/// 统计接口 DTO 映射（`InsightStats` / `HistoryStats`）。
library;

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

  /// 三个值必须都是非负整数；否则视为非法，调用方应进错误态而非显示 0。
  ///
  /// 注意：`highPriorityCount` 统计全部待处理高优先级洞察（跨天），
  /// `todayInsightCount` 统计今日新增洞察，因此允许 `highPriority > insights`。
  static InsightStats? tryParse(Map<String, dynamic> json) {
    final a = json['todayInsightCount'];
    final b = json['highPriorityCount'];
    final c = json['processedMessageCount'];
    if (a is! int || b is! int || c is! int) return null;
    if (a < 0 || b < 0 || c < 0) return null;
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
