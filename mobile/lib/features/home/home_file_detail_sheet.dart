import 'package:flutter/material.dart';

import '../../core/auth_store.dart';
import '../../core/download_service.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_bottom_sheet.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

/// 按文件名扩展名返回克制图标与柔和色槽。
({Color bg, Color fg, IconData icon}) homeFileTypeVisual(
  NmColors c,
  String fileName,
) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.pdf')) {
    return (bg: c.dangerSoft, fg: c.danger, icon: Icons.picture_as_pdf_outlined);
  }
  if (lower.endsWith('.xls') ||
      lower.endsWith('.xlsx') ||
      lower.endsWith('.csv')) {
    return (bg: c.successSoft, fg: c.success, icon: Icons.table_chart_outlined);
  }
  if (lower.endsWith('.ppt') || lower.endsWith('.pptx')) {
    return (bg: c.warningSoft, fg: c.warning, icon: Icons.slideshow_outlined);
  }
  if (lower.endsWith('.doc') ||
      lower.endsWith('.docx') ||
      lower.endsWith('.md')) {
    return (bg: c.brandSoft, fg: c.brand, icon: Icons.description_outlined);
  }
  return (
    bg: c.surfaceSubtle,
    fg: c.inkSecondary,
    icon: Icons.insert_drive_file_outlined,
  );
}

/// 首页文件详情与真下载紧凑抽屉（独立持态，驱动真实下载转圈与错误提示）。
class HomeFileDetailSheet extends StatefulWidget {
  const HomeFileDetailSheet({
    super.key,
    required this.file,
    required this.resolveUrl,
    required this.downloadService,
    required this.onSaved,
  });

  final FileInfo file;
  final Future<String?> Function() resolveUrl;
  final DownloadService downloadService;
  final ValueChanged<String> onSaved;

  static Future<void> show(
    BuildContext context, {
    required FileInfo file,
    required Future<String?> Function() resolveUrl,
    required DownloadService downloadService,
    required ValueChanged<String> onSaved,
  }) {
    return NmBottomSheet.showCompact<void>(
      context,
      child: HomeFileDetailSheet(
        file: file,
        resolveUrl: resolveUrl,
        downloadService: downloadService,
        onSaved: onSaved,
      ),
    );
  }

  @override
  State<HomeFileDetailSheet> createState() => _HomeFileDetailSheetState();
}

class _HomeFileDetailSheetState extends State<HomeFileDetailSheet> {
  bool _downloading = false;
  String _error = '';

  Future<void> _handleDownload() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _error = '';
    });
    try {
      final url = await widget.resolveUrl();
      if (!mounted) return;
      if (url == null) {
        setState(() => _error = '暂无法获取下载地址，请稍后重试');
        return;
      }
      final result = await widget.downloadService.download(
        url: url,
        fileName: widget.file.name.isEmpty ? '下载文件' : widget.file.name,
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
    final c = context.nmColors;
    final file = widget.file;
    final visual = homeFileTypeVisual(c, file.name);
    final metaParts = <String>[
      if (file.groupName.isNotEmpty) file.groupName,
      if (file.size.isNotEmpty) file.size,
      if (file.uploadTime.isNotEmpty) relativeUploadTime(file.uploadTime),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: visual.bg,
                  borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                ),
                child: Icon(visual.icon, size: 20, color: visual.fg),
              ),
              const SizedBox(width: NmSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      file.name.isEmpty ? '未命名文件' : file.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: NmTextStyles.sectionTitle.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                    if (metaParts.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        metaParts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NmTextStyles.caption.copyWith(
                          color: c.inkMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: NmSpace.sm),
            NmNotice(
              tone: NmNoticeTone.error,
              child: Text(_error),
            ),
          ],
          const SizedBox(height: NmSpace.md),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _downloading || file.id.isEmpty ? null : _handleDownload,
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
              label: Text(_downloading ? '下载中…' : '下载到本地'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(NmTokens.touchTarget),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
