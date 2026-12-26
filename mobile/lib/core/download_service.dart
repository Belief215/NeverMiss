import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import 'download_preferences_store.dart';
import 'server_url_validator.dart';

/// 下载结果。
class DownloadResult {
  const DownloadResult({required this.file, required this.bytes});

  /// 落盘后的文件。
  final File file;

  /// 写入字节数。
  final int bytes;

  /// 供界面展示的绝对路径。
  String get path => file.path;
}

/// 下载失败。`message` 面向用户，不含堆栈或内部地址。
class DownloadException implements Exception {
  const DownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 文件真正落盘。
///
/// ## 为什么需要它
///
/// 此前 App **根本不下载文件**：点「下载」只解析出一个 URL 然后关掉抽屉，
/// 用户拿不到任何东西。这里补上真实写入。
///
/// ## 位置策略（维护者决定：应用专属目录）
///
/// Android 10+ 的分区存储下，第三方应用**无法直接写公共 `/Download`**；
/// 要写得接 MediaStore 或申请 `MANAGE_EXTERNAL_STORAGE`（上架审核敏感）。
/// 因此这里写入应用专属目录，**不需要任何存储权限**，
/// 也避免了"权限只在 debug 生效、release 静默失效"这类老问题。
///
/// 用户可以自定义目录（仅本机、按账号隔离）。自定义目录若在下载时不可写
/// （被删除、无权限、指向文件而非目录），**回退到默认目录**并在结果里如实
/// 反映最终位置——不静默失败，也不假装写到了用户指定的地方。
class DownloadService {
  DownloadService({Dio? dio})
      : _dio = dio ?? Dio(BaseOptions(followRedirects: false));

  static CancelToken _sessionDownloadToken = CancelToken();

  /// 取消所有在途文件下载并重建会话令牌（切换服务器前调用）。
  static void cancelActiveDownloads([String reason = 'server_changed']) {
    if (!_sessionDownloadToken.isCancelled) {
      _sessionDownloadToken.cancel(reason);
    }
    _sessionDownloadToken = CancelToken();
  }

  static CancelToken _bindCancelToken(CancelToken? caller) {
    if (caller == null) return _sessionDownloadToken;
    final combined = CancelToken();
    void link(CancelToken source) {
      if (source.isCancelled) {
        if (!combined.isCancelled) combined.cancel(source.cancelError?.error);
        return;
      }
      source.whenCancel.then((err) {
        if (!combined.isCancelled) combined.cancel(err.error);
      });
    }

    link(caller);
    link(_sessionDownloadToken);
    return combined;
  }

  final Dio _dio;

  /// 默认下载目录（应用专属）。
  ///
  /// `getDownloadsDirectory()` 在部分平台返回 null，此时回退到
  /// 应用文档目录——两者都是应用专属、都无需权限。
  Future<Directory> defaultDirectory() async {
    final downloads = await getDownloadsDirectory();
    final base = downloads ?? await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/NeverMiss');
    await _ensureDir(dir);
    return dir;
  }

  /// 解析本次下载应使用的目录。
  ///
  /// 自定义目录不可用时回退默认目录，而不是让下载失败——
  /// 用户要的是文件，不是关于目录的错误提示。
  Future<Directory> resolveDirectory(String? accountId) async {
    final custom = await DownloadPreferencesStore.read(accountId);
    if (custom != null && custom.isNotEmpty) {
      final dir = Directory(custom);
      if (await _isUsableDir(dir)) return dir;
    }
    return defaultDirectory();
  }

  /// 下载 [url] 到 [fileName]。
  ///
  /// 带鉴权头：后端下发的是预签名地址，但群文件地址需要同源鉴权，
  /// 由调用方传入 `headers` 更安全——这里不自行读取登录态，
  /// 保持本类可测试（不依赖全局单例）。
  Future<DownloadResult> download({
    required String url,
    required String fileName,
    String? accountId,
    Map<String, String>? headers,
    void Function(int received, int? total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final trimmedUrl = url.trim();
    if (trimmedUrl.isEmpty) {
      throw const DownloadException('下载地址为空');
    }
    try {
      ServerUrlValidator.validateOutboundUrl(trimmedUrl);
    } on ServerUrlException catch (e) {
      throw DownloadException(e.message);
    }
    final safeName = sanitizeFileName(fileName);
    if (safeName.isEmpty) {
      throw const DownloadException('文件名无效');
    }

    final dir = await resolveDirectory(accountId);
    // 重名不覆盖：同一份文档下载两次不该互相顶掉，也不该让用户以为丢了文件。
    final target = await _uniqueTarget(dir, safeName);

    try {
      final response = await _dio.download(
        trimmedUrl,
        target.path,
        options: Options(
          headers: headers,
          followRedirects: false,
          validateStatus: (_) => true,
        ),
        onReceiveProgress: onProgress,
        cancelToken: _bindCancelToken(cancelToken),
      );
      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        await _cleanup(target);
        throw DownloadException('下载地址发生重定向（HTTP $status），已拦截');
      }
      if (status < 200 || status >= 300) {
        await _cleanup(target);
        throw DownloadException('下载失败（HTTP $status）');
      }
      if (!await target.exists()) {
        throw const DownloadException('下载未产生文件');
      }
      final length = await target.length();
      if (length <= 0) {
        await _cleanup(target);
        throw const DownloadException('下载到的文件为空');
      }
      return DownloadResult(file: target, bytes: length);
    } on DownloadException {
      rethrow;
    } on DioException catch (e) {
      await _cleanup(target);
      if (CancelToken.isCancel(e)) {
        throw const DownloadException('已取消下载');
      }
      throw const DownloadException('下载失败，请重试');
    } catch (_) {
      await _cleanup(target);
      throw const DownloadException('下载失败，请重试');
    }
  }

  /// 清洗文件名：去掉路径分隔符与控制字符，避免越出目标目录。
  ///
  /// 这不是"顺手做的美化"——文件名来自服务端与模型，
  /// `../../x` 这类输入必须在这里被挡住。
  static String sanitizeFileName(String raw) {
    final name = raw
        .replaceAll(RegExp(r'[\\/]'), '_')
        // 控制字符（含 NUL）在多数文件系统上非法
        .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '')
        .replaceAll(RegExp(r'^\.+'), '')
        .trim();
    // 只剩分隔符或点（如 `///` → `___`）：那是无效名字，不是有效文件名。
    // 不挡住的话会写出 `___` 这种垃圾文件，而调用方以为下载成功了。
    if (name.replaceAll(RegExp(r'[_\s.]'), '').isEmpty) return '';
    if (name.isEmpty) return '';
    // 过长的名字会被文件系统拒绝；保留扩展名，截断主体。
    if (name.length <= 120) return name;
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return name.substring(0, 120);
    final ext = name.substring(dot);
    final main = name.substring(0, dot);
    final keep = 120 - ext.length;
    return keep <= 0 ? name.substring(0, 120) : '${main.substring(0, keep)}$ext';
  }

  Future<bool> _isUsableDir(Directory dir) async {
    try {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      if (!await dir.exists()) return false;
      // 真写一次：`exists()` 为真但不可写（只读挂载、被撤销授权）很常见，
      // 只靠存在性判断会让下载在写入阶段才失败。
      final probe = File('${dir.path}/.nm_write_probe');
      await probe.writeAsBytes(const [0], flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _ensureDir(Directory dir) async {
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
  }

  /// 若同名文件已存在，追加 `(1)`、`(2)` … 直到不冲突。
  Future<File> _uniqueTarget(Directory dir, String name) async {
    var candidate = File('${dir.path}/$name');
    if (!await candidate.exists()) return candidate;

    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    for (var i = 1; i < 1000; i++) {
      candidate = File('${dir.path}/$base($i)$ext');
      if (!await candidate.exists()) return candidate;
    }
    // 极端情况：用时间戳兜底，保证不会覆盖已有文件。
    return File('${dir.path}/$base-${DateTime.now().millisecondsSinceEpoch}$ext');
  }

  Future<void> _cleanup(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 清理失败不影响错误上报。
    }
  }
}
