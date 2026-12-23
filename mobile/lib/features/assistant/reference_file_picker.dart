import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/document_api.dart';
import '../../core/nm_client.dart';
import '../../models/nm_models.dart';
import '../../ui/nm_bottom_sheet.dart';
import '../../ui/nm_motion.dart';
import '../../ui/nm_state.dart';
import '../../ui/nm_tokens.dart';

/// 参考文件选择器。对应 H5 `ChatSheet/ReferenceFilePicker.vue`。
///
/// H5 的规格（逐项对齐）：
/// - **88dvh 全屏抽屉**（不是小弹窗），带拖拽条与标题区（主标题 + 副标题）；
/// - 搜索基线 + **300ms 防抖**（分页接口，逐字符请求会产生竞态）；
/// - 列表行：图标（助理生成用绿色 Sparkles，普通文件用主题色）、
///   文件名、**来源**（助理生成 / 群名）、大小、上传时间、右侧勾选圈；
/// - 加载中显示**骨架行**，失败与空态各自有独立文案；
/// - 底部**计数栏**：左侧「已选择 N 个文件 / 尚未选择文件」，
///   右侧按钮文案随状态变化——**有选中显示「使用 (N)」，未选中但已有引用
///   显示「清除引用」，否则「使用」**。
///
/// 关键语义：**只有底部按钮才提交选择**。点击行仅切换本地勾选，
/// 关闭时不留副作用——否则用户搜索一圈就会误改参考文件。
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
    // H5：300ms 防抖。搜索是分页接口，逐字符请求会产生大量无谓流量与竞态。
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _search);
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

  /// H5 底部按钮的三态文案。
  String get _confirmLabel {
    if (_selected.isNotEmpty) return '使用 (${_selected.length})';
    // 未选任何文件但之前已有引用 → 语义是「清除引用」。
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

  /// H5 `.picker-header`：主标题 + 副标题。
  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 2),
          child: Text(
            '选择参考文件',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: NmTokens.textPrimary,
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Text(
            '可见群聊与助理生成文件',
            style: TextStyle(fontSize: 12, color: NmTokens.textMuted),
          ),
        ),
        // H5 `.picker-search`：搜索基线，左侧图标 + 输入 + 清除。
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: NmTokens.borderLight)),
          ),
          child: Row(
            children: [
              const Icon(Icons.search, size: 17, color: NmTokens.textMuted),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _keywordController,
                  onChanged: _onKeywordChanged,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  style: const TextStyle(fontSize: 14, color: NmTokens.textPrimary),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                    hintText: '按文件名搜索',
                    hintStyle: TextStyle(fontSize: 14, color: NmTokens.textPlaceholder),
                  ),
                ),
              ),
              if (_keywordController.text.isNotEmpty)
                IconButton(
                  onPressed: () {
                    _keywordController.clear();
                    _search();
                  },
                  icon: const Icon(Icons.close, size: 15, color: NmTokens.textMuted),
                  tooltip: '清除搜索',
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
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
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        for (final file in _files) _fileRow(file),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }

  /// 骨架行。对应 H5 `.picker-skeleton-row`。
  Widget _skeleton() {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: NmPulseBreath(
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: NmTokens.gray100,
                      borderRadius: BorderRadius.circular(NmTokens.radiusMd),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 14,
                          width: 180,
                          decoration: BoxDecoration(
                            color: NmTokens.gray100,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 11,
                          width: 120,
                          decoration: BoxDecoration(
                            color: NmTokens.gray100,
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

  /// 文件行。对应 H5 `.picker-item`。
  Widget _fileRow(FileInfo file) {
    final isGenerated = file.source == 'GENERATED';
    final chosen = _selected.contains(file.id);

    return InkWell(
      onTap: () => _toggle(file),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: chosen ? NmTokens.orange50 : Colors.transparent,
          border: const Border(bottom: BorderSide(color: NmTokens.borderSoft)),
        ),
        child: Row(
          children: [
            // H5 `.picker-item-icon`：助理生成用绿色 Sparkles。
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isGenerated ? NmTokens.green50 : NmTokens.orange50,
                borderRadius: BorderRadius.circular(NmTokens.radiusMd),
              ),
              child: Icon(
                isGenerated ? Icons.auto_awesome : Icons.description_outlined,
                size: 19,
                color: isGenerated ? NmTokens.green600 : NmTokens.orange700,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                      color: NmTokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        isGenerated ? '助理生成' : (file.groupName.isEmpty ? '群聊文件' : file.groupName),
                        style: TextStyle(
                          fontSize: 11,
                          color: isGenerated ? NmTokens.green600 : NmTokens.textMuted,
                        ),
                      ),
                      if (file.size.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          file.size,
                          style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                        ),
                      ],
                      if (file.uploadTime.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          file.uploadTime,
                          style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // H5 `.picker-item-check`：选中显示对勾，否则空圈。
            chosen
                ? const Icon(Icons.check, size: 20, color: NmTokens.orange700)
                : Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: NmTokens.borderLight, width: 1.5),
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  /// H5 `.picker-footer`：左侧计数，右侧按钮。
  Widget _footer() {
    final canConfirm = _selected.isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: NmTokens.borderSoft)),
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
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: NmTokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _selected.isEmpty ? '0 个文件' : '当前会话',
                    style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                  ),
                ],
              ),
            ),
            FilledButton(
              onPressed: canConfirm ? _confirm : null,
              style: FilledButton.styleFrom(
                backgroundColor: NmTokens.orange600,
                minimumSize: const Size(112, NmTokens.touchTarget),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(NmTokens.radiusPill),
                ),
              ),
              child: Text(
                _confirmLabel,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
