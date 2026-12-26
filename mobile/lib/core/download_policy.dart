/// 文件下载规则。复刻 H5 `SourceDetailSheet.vue` 的既有语义。
///
/// 这是从真实数据模型推导出的硬约束，而不是可以"顺手统一"的近似逻辑：
///
/// - **`GROUP`**：文件存在 `sys_file`，走 `POST /home/download/file`，
///   该接口只认 `sys_file.id`。
/// - **`GENERATED`**：文件存在 `generated_document`（Spec G3 刻意与
///   `sys_file` 分表），`/home/download/file` 查不到它。生成物的下载走
///   `POST /home/document/generated/{id}/download`（后端按 account_id 校验归属）。
///
/// 两套路由**不可互换**：拿生成物的 id 去问群文件路由只会得到"文件不存在"。
/// 因此这里绝不允许 GENERATED 回退到群文件路由——那会把一个明确的契约错误
/// 伪装成偶发失败。宁可显式不可下载，也不发起注定失败的请求。
///
/// 若后端已直接下发 `downloadUrl`（生成后立即返回的那一次），优先直接用。
class DownloadPolicy {
  const DownloadPolicy._();

  static const String sourceGroup = 'GROUP';
  static const String sourceGenerated = 'GENERATED';

  static bool _isNonFileType(String? type) {
    final normalized = (type ?? '').trim().toLowerCase();
    return normalized.isNotEmpty && normalized != 'file';
  }

  /// 是否具备下载能力。UI 据此决定是否显示下载入口。
  ///
  /// 非文件引用（如 `task` / `insight` / `message`）即使携带了 `source` 或 `id`
  /// 也**绝不可**被判定为可下载文件，防止跨表 ID 碰撞与误导性下载提示。
  static bool canDownload({
    String? type,
    required String? source,
    required String id,
    String? downloadUrl,
  }) {
    if (_isNonFileType(type)) return false;
    if ((downloadUrl ?? '').isNotEmpty) return true;
    if (id.isEmpty) return false;
    if (source == sourceGroup) return true;
    // 生成物有**自己的**下载路由（按 account_id 校验归属）。
    if (source == sourceGenerated) return true;
    return false;
  }

  /// 解析最终下载地址。
  ///
  /// 返回 null 表示**不可下载**，调用方应提示用户而不是发起请求。
  /// 需要后端换取地址时返回对应的 target，由调用方带上鉴权头去取。
  static DownloadTarget? resolve({
    String? type,
    required String? source,
    required String id,
    String? downloadUrl,
  }) {
    if (_isNonFileType(type)) return null;
    if ((downloadUrl ?? '').isNotEmpty) {
      return DownloadTarget.direct(downloadUrl!);
    }
    if (id.isEmpty) return null;
    if (source == sourceGroup) {
      return DownloadTarget.viaGroupFileRoute(id);
    }
    if (source == sourceGenerated) {
      // 关键：走生成物自己的路由，**绝不**回退到群文件路由——
      // 两者分表，用生成物 id 问群文件接口必然失败。
      return DownloadTarget.viaGeneratedRoute(id);
    }
    return null;
  }
}

/// 下载目标。
class DownloadTarget {
  const DownloadTarget._(this.directUrl, this.groupFileId, this.generatedId);

  const DownloadTarget.direct(String url) : this._(url, null, null);
  const DownloadTarget.viaGroupFileRoute(String id) : this._(null, id, null);
  const DownloadTarget.viaGeneratedRoute(String id) : this._(null, null, id);

  /// 后端已下发的完整地址。
  final String? directUrl;

  /// 需要调用 `/home/download/file` 换取的 `sys_file.id`。
  final String? groupFileId;

  /// 需要调用 `/home/document/generated/{id}/download` 换取的生成物 ID。
  final String? generatedId;

  bool get needsServerExchange => groupFileId != null || generatedId != null;
}
