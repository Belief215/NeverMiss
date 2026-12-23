import '../core/nm_client.dart';

/// 首页相关接口。对应 `frontend/src/api/insight.js` 中 `/home/*` 部分。
class HomeApi {
  HomeApi(this._client);

  final NmClient _client;

  /// `GET /home/daily-summary` → { status, text, ... }
  Future<Map<String, dynamic>> dailySummary() async {
    return _client.request<Map<String, dynamic>>('/home/daily-summary');
  }

  /// `POST /home/daily-summary/generate`
  Future<Map<String, dynamic>> generateDailySummary() async {
    return _client.request<Map<String, dynamic>>(
      '/home/daily-summary/generate',
      method: 'POST',
    );
  }

  /// `GET /home/key/task` → 分页任务
  Future<Map<String, dynamic>> keyTasks({int current = 1, int size = 20}) async {
    return _client.request<Map<String, dynamic>>(
      '/home/key/task',
      params: {'current': current, 'size': size},
    );
  }

  /// `GET /home/work/schedule?date=YYYY-MM-01` → 该月日程
  Future<List<dynamic>> workSchedule(String monthFirstDay) async {
    final data = await _client.request<dynamic>(
      '/home/work/schedule',
      params: {'date': monthFirstDay},
    );
    return data is List ? data : const [];
  }

  /// `GET /home/today/file` → **List**（`Result<List<FileInfoVO>>`）
  ///
  /// 注意：这里**不是**分页信封。同一控制器里 `/key/task` 返回 PageDTO，
  /// `/today/file` 返回 List，两者形状不同——照抄其中一个会直接抛类型错误。
  Future<List<dynamic>> collectedFiles({int current = 1, int size = 20}) async {
    final data = await _client.request<dynamic>(
      '/home/today/file',
      params: {'current': current, 'size': size},
    );
    return data is List ? data : const [];
  }
}

/// AI 洞察接口。
class InsightApi {
  InsightApi(this._client);

  final NmClient _client;

  /// `GET /insight/stats` → { insights, highPriority, analyzed }
  Future<Map<String, dynamic>> stats() async {
    return _client.request<Map<String, dynamic>>('/insight/stats');
  }

  /// `GET /insight/tasks/page` → PageDTO
  Future<Map<String, dynamic>> tasksPage({
    String filterType = 'ALL',
    int current = 1,
    int size = 20,
  }) async {
    return _client.request<Map<String, dynamic>>(
      '/insight/tasks/page',
      params: {'filterType': filterType, 'current': current, 'size': size},
    );
  }

  /// `GET /insight/tasks/{id}/context` → 原文上下文
  Future<List<dynamic>> taskContext(Object id) async {
    final data = await _client.request<dynamic>(
      '/insight/tasks/${Uri.encodeComponent('$id')}/context',
    );
    return data is List ? data : const [];
  }

  /// `POST /insight/tasks/{id}/archive`
  Future<void> archiveTask(Object id) async {
    await _client.request<dynamic>(
      '/insight/tasks/${Uri.encodeComponent('$id')}/archive',
      method: 'POST',
    );
  }
}

/// 历史页接口。身份与可见群组由后端从 JWT 解析——前端不传 accountId/groupIds。
class HistoryApi {
  HistoryApi(this._client);

  final NmClient _client;

  /// `GET /history/items`
  Future<Map<String, dynamic>> items({
    String? keyword,
    String? types,
    String? from,
    String? to,
    int current = 1,
    int size = 20,
  }) async {
    return _client.request<Map<String, dynamic>>(
      '/history/items',
      params: {
        'keyword': keyword,
        'types': types,
        'from': from,
        'to': to,
        'current': current,
        'size': size,
      },
    );
  }

  /// `GET /history/stats` → { recordCount, fileCount, groupCount, messageCount }
  Future<Map<String, dynamic>> stats({
    String? keyword,
    String? types,
    String? from,
    String? to,
  }) async {
    return _client.request<Map<String, dynamic>>(
      '/history/stats',
      params: {'keyword': keyword, 'types': types, 'from': from, 'to': to},
    );
  }

  /// `GET /history/summaries` → 每日 AI 摘要（倒序）
  Future<List<dynamic>> summaries({String? from, String? to}) async {
    final data = await _client.request<dynamic>(
      '/history/summaries',
      params: {'from': from, 'to': to},
    );
    return data is List ? data : const [];
  }
}

/// 群聊来源接口。
class GroupSourceModel {
  const GroupSourceModel({
    required this.id,
    required this.name,
    required this.platform,
    required this.monitoring,
  });

  final String id;
  final String name;
  final String platform;
  final bool monitoring;

  factory GroupSourceModel.fromJson(Map<String, dynamic> json) {
    return GroupSourceModel(
      id: '${json['groupOpenId'] ?? json['id'] ?? ''}',
      name: '${json['groupName'] ?? json['name'] ?? '未命名群组'}',
      platform: '${json['platformTypeDesc'] ?? json['platform'] ?? ''}',
      monitoring: json['isMonitoring'] == true,
    );
  }
}

class GroupSourcesApiFull {
  GroupSourcesApiFull(this._client);

  final NmClient _client;

  /// `GET /group-sources` → { stats, groups }
  Future<Map<String, dynamic>> list() async {
    return _client.request<Map<String, dynamic>>('/group-sources');
  }

  /// `GET /group-sources/authorization/platforms`
  Future<List<dynamic>> platforms() async {
    final data = await _client.request<dynamic>('/group-sources/authorization/platforms');
    return data is List ? data : const [];
  }

  /// `PATCH /group-sources/{groupId}/monitoring`
  ///
  /// 后端 `GroupSourceMonitoringUpdateDTO` 需要两个字段：
  /// - `platformIdentityId`：同一个 groupId 可能挂在多个平台身份下，
  ///   不带它后端无法确定更新哪一条来源关系；
  /// - `monitoringEnabled`：**不是** `isMonitoring`。
  ///
  /// 此前这里只传了 `{'isMonitoring': enabled}`——字段名错误且缺少身份，
  /// 后端会收不到有效参数，表现为开关切换总是失败。
  Future<void> setMonitoring(
    String groupId, {
    required Object? platformIdentityId,
    required bool monitoringEnabled,
  }) async {
    await _client.request<dynamic>(
      '/group-sources/${Uri.encodeComponent(groupId)}/monitoring',
      method: 'PATCH',
      data: {
        'platformIdentityId': platformIdentityId,
        'monitoringEnabled': monitoringEnabled,
      },
    );
  }
}
