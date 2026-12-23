/// 后端核心业务 DTO 映射（`ExtractedItem` / `FileInfo` / `DailySummary` / `PageDto`）。
/// 字段来源是 Java VO（`com.nevermiss.model.vo`）。
library;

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
      generatedAt: json['generatedAt'] == null
          ? null
          : DateTime.tryParse('${json['generatedAt']}'),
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
