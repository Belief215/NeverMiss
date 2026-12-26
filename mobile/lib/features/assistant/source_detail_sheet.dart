import 'package:flutter/material.dart';

import '../../api/document_api.dart';
import '../../api/home_api.dart';
import '../../core/auth_store.dart';
import '../../core/download_policy.dart';
import '../../core/download_service.dart';
import '../../core/nm_client.dart';
import '../../ui/nm_bottom_sheet.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

/// AI 回答「相关来源」详情抽屉。
///
/// 严格按 `citation['type']` 分流展示：
/// - `file`（或明确含文件名/下载链接的旧格式）：展示文件属性与真实下载按钮；
/// - `task` / `insight` / `message` / 其他非文件来源：展示对应业务类型与原始群聊上下文，
///   **绝不**展示「在线文件」徽标或文件下载提示，彻底避免跨表 ID 误判。
class SourceDetailSheet extends StatefulWidget {
  const SourceDetailSheet({
    super.key,
    required this.client,
    required this.citation,
    required this.downloadService,
    required this.onSaved,
  });

  final NmClient client;
  final Map<String, dynamic> citation;
  final DownloadService downloadService;
  final ValueChanged<String> onSaved;

  static Future<void> show(
    BuildContext context, {
    required NmClient client,
    required Map<String, dynamic> citation,
    required DownloadService downloadService,
    required ValueChanged<String> onSaved,
  }) {
    return NmBottomSheet.showCompact<void>(
      context,
      child: SourceDetailSheet(
        client: client,
        citation: citation,
        downloadService: downloadService,
        onSaved: onSaved,
      ),
    );
  }

  /// 判断来源是否为文件类型。
  ///
  /// 仅当 `type == 'file'`，或缺失 `type` 但明确包含 `fileName` / `downloadUrl`
  /// 时按文件处理；其余类型（`task` / `insight` / `message` 等）一律视为非文件来源。
  static bool isFileCitation(Map<String, dynamic> citation) {
    final type = '${citation['type'] ?? ''}'.trim().toLowerCase();
    if (type == 'file') return true;
    if (type.isNotEmpty) return false;
    return '${citation['fileName'] ?? ''}'.trim().isNotEmpty ||
        '${citation['downloadUrl'] ?? ''}'.trim().isNotEmpty;
  }

  @override
  State<SourceDetailSheet> createState() => _SourceDetailSheetState();
}

class _SourceDetailSheetState extends State<SourceDetailSheet> {
  late final DocumentApi _documentApi = DocumentApi(widget.client);
  late final InsightApi _insightApi = InsightApi(widget.client);

  bool _downloading = false;
  String _error = '';

  bool _loadingContext = false;
  bool _contextLoaded = false;
  List<Map<String, dynamic>> _contextMessages = const [];

  String get _type => '${widget.citation['type'] ?? ''}'.trim().toLowerCase();
  String get _id => '${widget.citation['id'] ?? ''}'.trim();
  bool get _isFile => SourceDetailSheet.isFileCitation(widget.citation);

  DownloadTarget? get _downloadTarget {
    if (!_isFile) return null;
    return DownloadPolicy.resolve(
      type: 'file',
      source: widget.citation['source'] as String?,
      id: _id,
      downloadUrl: widget.citation['downloadUrl'] as String?,
    );
  }

  @override
  void initState() {
    super.initState();
    if (!_isFile && (_type == 'task' || _type == 'insight') && _id.isNotEmpty) {
      _loadContext();
    }
  }

  Future<void> _loadContext() async {
    setState(() => _loadingContext = true);
    try {
      final raw = await _insightApi.taskContext(_id);
      if (!mounted) return;
      setState(() {
        _contextMessages = raw.whereType<Map<String, dynamic>>().toList();
        _contextLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _contextLoaded = true);
    } finally {
      if (mounted) setState(() => _loadingContext = false);
    }
  }

  Future<String?> _resolveDownloadUrl(DownloadTarget target) async {
    if (target.directUrl != null) return target.directUrl;
    try {
      if (target.groupFileId != null) {
        final url = await _documentApi.downloadUrl(target.groupFileId!);
        return url.isEmpty ? null : url;
      }
      if (target.generatedId != null) {
        final url = await _documentApi.generatedDownloadUrl(target.generatedId!);
        return url.isEmpty ? null : url;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> _handleDownload() async {
    final target = _downloadTarget;
    if (_downloading || target == null) return;
    setState(() {
      _downloading = true;
      _error = '';
    });
    try {
      final url = await _resolveDownloadUrl(target);
      if (!mounted) return;
      if (url == null) {
        setState(() => _error = '无法获取下载地址，请稍后重试');
        return;
      }
      final name =
          '${widget.citation['title'] ?? widget.citation['fileName'] ?? '下载文件'}';
      final result = await widget.downloadService.download(
        url: url,
        fileName: name,
        accountId: AuthStore.instance.accountIdSync,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onSaved(result.path);
    } on DownloadException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '下载失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _isFile ? _buildFileDetail(context) : _buildNonFileDetail(context);
  }

  Widget _buildFileDetail(BuildContext context) {
    final c = context.nmColors;
    final citation = widget.citation;
    final isGenerated = citation['source'] == DownloadPolicy.sourceGenerated;
    final hasTarget = _downloadTarget != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NmBadge(
            label: isGenerated ? '助理生成文件' : '在线文件',
            tone: isGenerated ? NmBadgeTone.success : NmBadgeTone.brand,
            compact: true,
          ),
          const SizedBox(height: NmSpace.xs),
          Text(
            '${citation['title'] ?? citation['fileName'] ?? '未命名文件'}',
            style: NmTextStyles.sectionTitle.copyWith(color: c.inkPrimary),
          ),
          if (citation['groupName'] != null &&
              '${citation['groupName']}'.trim().isNotEmpty) ...[
            const SizedBox(height: NmSpace.xs),
            Text(
              '来源群聊：${citation['groupName']}',
              style: NmTextStyles.caption.copyWith(color: c.inkMuted),
            ),
          ],
          if (!hasTarget) ...[
            const SizedBox(height: NmSpace.sm),
            Text(
              '该文件当前没有可用的下载地址。',
              style: NmTextStyles.caption.copyWith(color: c.inkMuted),
            ),
          ],
          if (_error.isNotEmpty) ...[
            const SizedBox(height: NmSpace.sm),
            NmNotice(
              tone: NmNoticeTone.error,
              child: Text(_error),
            ),
          ],
          const SizedBox(height: NmSpace.md),
          if (hasTarget)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _downloading ? null : _handleDownload,
                icon: _downloading
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.inkInverse,
                        ),
                      )
                    : const Icon(Icons.download_rounded, size: 18),
                label: Text(_downloading ? '下载中…' : '下载'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(NmTokens.touchTarget),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNonFileDetail(BuildContext context) {
    final c = context.nmColors;
    final citation = widget.citation;
    final (badgeLabel, badgeTone) = switch (_type) {
      'task' => ('任务来源', NmBadgeTone.brand),
      'insight' => ('洞察来源', NmBadgeTone.warning),
      'message' => ('消息来源', NmBadgeTone.neutral),
      _ => ('相关来源', NmBadgeTone.neutral),
    };
    final title = '${citation['title'] ?? '未命名来源'}';
    final groupName = '${citation['groupName'] ?? ''}'.trim();
    final snippet = '${citation['snippet'] ?? citation['content'] ?? ''}'.trim();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NmBadge(
            label: badgeLabel,
            tone: badgeTone,
            compact: true,
          ),
          const SizedBox(height: NmSpace.xs),
          Text(
            title,
            style: NmTextStyles.sectionTitle.copyWith(color: c.inkPrimary),
          ),
          if (groupName.isNotEmpty) ...[
            const SizedBox(height: NmSpace.xs),
            Text(
              '来源群聊：$groupName',
              style: NmTextStyles.caption.copyWith(color: c.inkMuted),
            ),
          ],
          if (snippet.isNotEmpty) ...[
            const SizedBox(height: NmSpace.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(NmSpace.sm),
              decoration: BoxDecoration(
                color: c.surfaceSubtle,
                borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                border: Border.all(color: c.borderHairline),
              ),
              child: Text(
                snippet,
                style: NmTextStyles.body.copyWith(
                  fontSize: 13.5,
                  height: 1.6,
                  color: c.inkSecondary,
                ),
              ),
            ),
          ],
          if (_loadingContext) ...[
            const SizedBox(height: NmSpace.md),
            Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: c.brand,
                  ),
                ),
                const SizedBox(width: NmSpace.xs),
                Text(
                  '正在加载关联原文…',
                  style: NmTextStyles.caption.copyWith(color: c.inkMuted),
                ),
              ],
            ),
          ] else if (_contextMessages.isNotEmpty) ...[
            const SizedBox(height: NmSpace.md),
            Text(
              '关联群聊原文（${_contextMessages.length} 条）',
              style: NmTextStyles.label.copyWith(color: c.inkMuted),
            ),
            const SizedBox(height: NmSpace.xs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView.separated(
                shrinkWrap: true,
                physics: NmScrollPhysics.sheet,
                itemCount: _contextMessages.length,
                separatorBuilder: (_, _) => const SizedBox(height: NmSpace.xs),
                itemBuilder: (_, i) => _contextBubble(c, _contextMessages[i]),
              ),
            ),
          ] else if (_contextLoaded && snippet.isEmpty) ...[
            const SizedBox(height: NmSpace.sm),
            Text(
              '该来源为群聊提取记录，可在对应任务或历史页查看完整信息。',
              style: NmTextStyles.caption.copyWith(color: c.inkMuted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _contextBubble(NmColors c, Map<String, dynamic> msg) {
    final sender = '${msg['senderName'] ?? msg['senderOpenId'] ?? '群成员'}'.trim();
    final content = '${msg['content'] ?? msg['fileName'] ?? '[消息]'}';
    final time = '${msg['timeText'] ?? ''}'.trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(NmSpace.sm),
      decoration: BoxDecoration(
        color: c.surfaceSubtle,
        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        border: Border.all(color: c.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  sender.isEmpty ? '群成员' : sender,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: NmTextStyles.label.copyWith(
                    fontSize: 12,
                    color: c.inkPrimary,
                  ),
                ),
              ),
              if (time.isNotEmpty)
                Text(
                  time,
                  style: NmTextStyles.caption.copyWith(
                    fontSize: 11,
                    color: c.inkPlaceholder,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            content,
            style: NmTextStyles.body.copyWith(
              fontSize: 13,
              height: 1.55,
              color: c.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
