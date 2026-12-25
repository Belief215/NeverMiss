import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/document_api.dart';
import '../../core/nm_client.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_bottom_sheet.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_tokens.dart';
import '../../ui/nm_widgets.dart';

/// 参考文件选择器（M4-2a：接入 `NmSheetHeader`、品牌钴蓝体系与 `NmScrollPhysics`）。
///
/// 保持核心业务语义：300ms 搜索防抖、本地勾选无副作用、仅底部按钮提交选择。
class ReferenceFilePicker extends StatefulWidget {
  const ReferenceFilePicker({
    super.key,
    required this.client,
    this.multiSelect = false,
  });

  final NmClient client;
  final bool multiSelect;

  /// 返回用户确认的文件；取消返回 null。
  static Future<List<FileInfo>?> show(
    BuildContext context, {
    required NmClient client,
    bool multiSelect = false,
  }) {
    return NmBottomSheet.show<List<FileInfo>>(
      context,
      heightFactor: 0.88,
      child: ReferenceFilePicker(client: client, multiSelect: multiSelect),
    );
  }

  @override
  State<ReferenceFilePicker> createState() => _ReferenceFilePickerState();
}

class _ReferenceFilePickerState extends State<ReferenceFilePicker> {
  late final DocumentApi _api = DocumentApi(widget.client);
  final _keywordController = TextEditingController();

  Timer? _debounce;
  bool _loading = false;
  String _error = '';
  List<FileInfo> _files = const [];
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _keywordController.dispose();
    super.dispose();
  }

  void _onKeywordChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _search);
    setState(() {});
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final keyword = _keywordController.text.trim();
      final page = await _api.referenceFiles(
        keyword: keyword.isEmpty ? null : keyword,
      );
      if (!mounted) return;
      setState(() => _files = page.rows);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggle(FileInfo file) {
    final id = file.id;
    setState(() {
      if (widget.multiSelect) {
        _selected.contains(id) ? _selected.remove(id) : _selected.add(id);
      } else {
        _selected
          ..clear()
          ..add(id);
      }
    });
  }

  void _confirm() {
    final picked = _files.where((f) => _selected.contains(f.id)).toList();
    Navigator.of(context).pop(picked);
  }

  String get _confirmLabel {
    if (_selected.isNotEmpty) return '使用 (${_selected.length})';
    return '使用';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _header(),
        Expanded(child: _list()),
        _footer(),
      ],
    );
  }

  Widget _header() {
    final c = context.nmColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const NmSheetHeader(
          title: '选择参考文件',
          subtitle: '可见群聊与助理生成文件',
          showDivider: false,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(NmSpace.md, 0, NmSpace.md, NmSpace.sm),
          child: Container(
            decoration: BoxDecoration(
              color: c.surfaceSubtle,
              borderRadius: BorderRadius.circular(NmTokens.radiusMd),
              border: Border.all(color: c.borderHairline),
            ),
            child: Row(
              children: [
                const SizedBox(width: NmSpace.sm),
                Icon(Icons.search_rounded, size: 18, color: c.inkMuted),
                const SizedBox(width: NmSpace.xs),
                Expanded(
                  child: TextField(
                    controller: _keywordController,
                    onChanged: _onKeywordChanged,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    style: TextStyle(fontSize: 14, color: c.inkPrimary),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                      hintText: '按文件名搜索',
                      hintStyle: TextStyle(
                        fontSize: 14,
                        color: c.inkPlaceholder,
                      ),
                    ),
                  ),
                ),
                if (_keywordController.text.isNotEmpty)
                  IconButton(
                    onPressed: () {
                      _keywordController.clear();
                      setState(() {});
                      _search();
                    },
                    icon: Icon(Icons.close_rounded, size: 16, color: c.inkMuted),
                    tooltip: '清除搜索',
                    constraints: const BoxConstraints(
                      minWidth: NmTokens.touchTarget,
                      minHeight: NmTokens.touchTarget,
                    ),
                  ),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: c.divider),
      ],
    );
  }

  Widget _list() {
    if (_loading && _files.isEmpty) return _skeleton();
    if (_error.isNotEmpty && _files.isEmpty) {
      return NmStateView.error(
        title: '文件加载失败',
        description: _error,
        onRetry: _search,
        retryLabel: '重新加载',
      );
    }
    if (_files.isEmpty) {
      final keyword = _keywordController.text.trim();
      return NmStateView.empty(
        icon: Icons.inbox_outlined,
        title: keyword.isEmpty ? '暂无可用参考文件' : '未找到相关文件',
        description: keyword.isEmpty
            ? '当前账号没有可用文件'
            : '没有匹配“$keyword”的结果',
      );
    }

    return ListView(
      physics: NmScrollPhysics.bouncing,
      padding: const EdgeInsets.symmetric(horizontal: NmSpace.md),
      children: [
        for (final file in _files) _fileRow(file),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: NmSpace.md),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
        const SizedBox(height: NmSpace.sm),
      ],
    );
  }

  Widget _skeleton() {
    final c = context.nmColors;
    return ListView(
      physics: NmScrollPhysics.bouncing,
      padding: const EdgeInsets.symmetric(horizontal: NmSpace.md),
      children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: NmPulseBreath(
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: c.surfaceSubtle,
                      borderRadius: BorderRadius.circular(NmTokens.radiusSm),
                    ),
                  ),
                  const SizedBox(width: NmSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 14,
                          width: 180,
                          decoration: BoxDecoration(
                            color: c.surfaceSubtle,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: NmSpace.xs),
                        Container(
                          height: 11,
                          width: 120,
                          decoration: BoxDecoration(
                            color: c.surfaceSubtle,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _fileRow(FileInfo file) {
    final c = context.nmColors;
    final isGenerated = file.source == 'GENERATED';
    final chosen = _selected.contains(file.id);

    return InkWell(
      onTap: () => _toggle(file),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: NmSpace.sm, horizontal: 4),
        decoration: BoxDecoration(
          color: chosen ? c.brandSoft.withValues(alpha: 0.65) : Colors.transparent,
          border: Border(bottom: BorderSide(color: c.divider)),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isGenerated ? c.successSoft : c.brandSoft,
                borderRadius: BorderRadius.circular(NmTokens.radiusSm),
              ),
              child: Icon(
                isGenerated ? Icons.auto_awesome : Icons.description_outlined,
                size: 18,
                color: isGenerated ? c.success : c.brand,
              ),
            ),
            const SizedBox(width: NmSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: NmTextStyles.bodyStrong.copyWith(
                      fontWeight: FontWeight.w500,
                      color: c.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: NmSpace.xxs),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          isGenerated
                              ? '助理生成'
                              : (file.groupName.isEmpty ? '群聊文件' : file.groupName),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: NmTextStyles.caption.copyWith(
                            fontSize: 11,
                            color: isGenerated ? c.success : c.inkMuted,
                          ),
                        ),
                      ),
                      if (file.size.isNotEmpty) ...[
                        const SizedBox(width: NmSpace.xs),
                        Text(
                          file.size,
                          style: NmTextStyles.caption.copyWith(
                            fontSize: 11,
                            color: c.inkMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                      if (file.uploadTime.isNotEmpty) ...[
                        const SizedBox(width: NmSpace.xs),
                        Text(
                          file.uploadTime,
                          style: NmTextStyles.caption.copyWith(
                            fontSize: 11,
                            color: c.inkPlaceholder,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: NmSpace.xs),
            chosen
                ? Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.brand,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.check_rounded, size: 14, color: c.inkInverse),
                  )
                : Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: c.borderStrong, width: 1.5),
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  Widget _footer() {
    final c = context.nmColors;
    final canConfirm = _selected.isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, NmSpace.sm, 20, NmSpace.sm),
      decoration: BoxDecoration(
        color: c.surfaceCard,
        border: Border(top: BorderSide(color: c.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selected.isEmpty ? '尚未选择文件' : '已选择 ${_selected.length} 个文件',
                    style: NmTextStyles.bodyStrong.copyWith(
                      fontSize: 13.5,
                      color: c.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _selected.isEmpty ? '0 个文件' : '当前会话',
                    style: NmTextStyles.caption.copyWith(
                      fontSize: 11,
                      color: c.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            FilledButton(
              onPressed: canConfirm ? _confirm : null,
              style: FilledButton.styleFrom(
                backgroundColor: c.brand,
                minimumSize: const Size(112, NmTokens.touchTarget),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                ),
              ),
              child: Text(
                _confirmLabel,
                style: NmTextStyles.bodyStrong.copyWith(
                  fontSize: 13.5,
                  color: c.inkInverse,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
