import '../core/nm_client.dart';
import '../models/nm_models.dart';

/// 生成的文档。对应 `GeneratedDocumentVO`。
class GeneratedDocument {
  const GeneratedDocument({
    required this.id,
    required this.fileName,
    required this.kind,
    required this.fileSize,
    required this.downloadUrl,
  });

  final String id;
  final String fileName;
  final String kind;
  final int? fileSize;
  final String downloadUrl;

  factory GeneratedDocument.fromJson(Map<String, dynamic> json) {
    return GeneratedDocument(
      id: '${json['id'] ?? ''}',
      fileName: '${json['fileName'] ?? ''}',
      kind: '${json['kind'] ?? ''}',
      fileSize: json['fileSize'] is int ? json['fileSize'] as int : null,
      downloadUrl: '${json['downloadUrl'] ?? ''}',
    );
  }
}

/// 文件与文档能力。对应 `frontend/src/api/document.js`。
///
/// 身份与可见群组由后端从 JWT 解析——**前端不传 accountId / groupIds**。
class DocumentApi {
  DocumentApi(this._client);

  final NmClient _client;

  /// `GET /home/document/reference-files` → PageDTO
  Future<PageDto<FileInfo>> referenceFiles({
    String? keyword,
    int current = 1,
    int size = 20,
  }) async {
    final data = await _client.request<Map<String, dynamic>>(
      '/home/document/reference-files',
      params: {'keyword': keyword, 'current': current, 'size': size},
    );
    return PageDto<FileInfo>.fromJson(data, FileInfo.fromJson);
  }

  /// `POST /home/document/generate` → 生成后的文档。
  ///
  /// 请求体只表达"用户已确认的提案"，**不含任何 fileId 之外的越权参数**；
  /// 参考文件必须由用户在界面上显式选择。
  Future<GeneratedDocument> generate({
    required String referenceFileId,
    required String fileName,
    required String outputKind,
    required Map<String, dynamic> content,
  }) async {
    final data = await _client.request<Map<String, dynamic>>(
      '/home/document/generate',
      method: 'POST',
      data: {
        'action': 'GENERATE',
        'referenceFileId': referenceFileId,
        'fileName': fileName,
        'outputKind': outputKind,
        'content': content,
      },
    );
    return GeneratedDocument.fromJson(data);
  }

  /// `POST /home/document/generate` → 从零创建一份新文档。
  ///
  /// 与 [generate] 的区别：**不需要参考文件**。此前每条路径都强制要求模板，
  /// 用户说"帮我写份周报"时无路可走。内容仍是结构化字段，由服务端渲染，
  /// 模型不产出字节。
  Future<GeneratedDocument> create({
    required String fileName,
    required String outputKind,
    required Map<String, dynamic> createContent,
  }) async {
    final data = await _client.request<Map<String, dynamic>>(
      '/home/document/generate',
      method: 'POST',
      data: {
        'action': 'CREATE',
        'fileName': fileName,
        'outputKind': outputKind,
        'createContent': createContent,
      },
    );
    return GeneratedDocument.fromJson(data);
  }

  /// `POST /home/document/convert?fileId=..&targetFormat=..`
  ///
  /// 查询串直接拼进路径：H5 的 `request.js` 只在 GET 时把 params 拼到 URL，
  /// 而后端这个端点是 POST + query。若走 params 参数，POST 分支会把它们丢掉。
  Future<GeneratedDocument> convert(Object fileId, String targetFormat) async {
    final query =
        'fileId=${Uri.encodeComponent('$fileId')}'
        '&targetFormat=${Uri.encodeComponent(targetFormat)}';
    final data = await _client.request<Map<String, dynamic>>(
      '/home/document/convert?$query',
      method: 'POST',
    );
    return GeneratedDocument.fromJson(data);
  }

  /// `POST /home/download/file?fileId=..` → 带鉴权的下载地址。
  ///
  /// 同样把查询串拼进路径（POST + query）。文件名不在这里拼装：
  /// 地址由后端下发，客户端只负责用同一个 token 去取。
  Future<String> downloadUrl(Object fileId) async {
    final data = await _client.request<dynamic>(
      '/home/download/file?fileId=${Uri.encodeComponent('$fileId')}',
      method: 'POST',
    );
    return data is String ? data : '${data ?? ''}';
  }

  // ---------- 生成物管理（账号级隔离）----------
  //
  // 与群文件是**两套规则**：生成物按 account_id 隔离、仅创建者可见可删；
  // 群文件按 group_id 在群内共享、删除归群主。因此生成物不能走
  // `/home/download/file`（那查的是 sys_file），必须用下面这组端点。

  /// `GET /home/document/generated` → 当前账号的生成物分页。
  Future<PageDto<GeneratedDocument>> generatedDocuments({
    int current = 1,
    int size = 20,
    String? kind,
  }) async {
    final data = await _client.request<Map<String, dynamic>>(
      '/home/document/generated',
      params: {
        'current': current,
        'size': size,
        if (kind != null && kind.isNotEmpty) 'kind': kind,
      },
    );
    return PageDto<GeneratedDocument>.fromJson(data, GeneratedDocument.fromJson);
  }

  /// `POST /home/document/generated/{id}/download` → 换取下载地址。
  Future<String> generatedDownloadUrl(Object id) async {
    final data = await _client.request<dynamic>(
      '/home/document/generated/${Uri.encodeComponent('$id')}/download',
      method: 'POST',
    );
    return data is String ? data : '${data ?? ''}';
  }

  /// `DELETE /home/document/generated/{id}` → 删除生成物（仅创建者）。
  ///
  /// 后端幂等：重复删除或 ID 不属于当前账号都返回成功，不泄露存在性。
  Future<void> deleteGeneratedDocument(Object id) async {
    await _client.request<dynamic>(
      '/home/document/generated/${Uri.encodeComponent('$id')}',
      method: 'DELETE',
    );
  }
}
