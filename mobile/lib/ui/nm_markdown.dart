import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/markdown_parser.dart';
import 'nm_tokens.dart';

/// Markdown 渲染组件。对应 H5 的 `MarkdownMessage.vue`。
///
/// 安全语义全部由 [NmMarkdownParser] 保证，这里只负责把已解析的节点画出来：
/// - 链接只在解析阶段就已过滤 scheme，渲染层不再二次判断；
/// - 图片在解析阶段已降级为文本，因此这里**没有 Image 分支**；
/// - 原始 HTML 在解析阶段就是普通文本，不会被当作标记。
///
/// 做成 StatefulWidget 的唯一原因：链接点击需要 `TapGestureRecognizer`，
/// 而它必须被 dispose，否则每次重建都会泄漏。
class NmMarkdown extends StatefulWidget {
  const NmMarkdown({
    super.key,
    required this.content,
    this.onCopyCode,
    this.onOpenLink,
    this.textColor,
  });

  final String content;
  final void Function(String code)? onCopyCode;

  /// 打开链接。**必须由调用方提供**：组件本身不做任何跳转，避免在渲染层
  /// 埋下外部导航副作用。
  final void Function(String href)? onOpenLink;
  final Color? textColor;

  @override
  State<NmMarkdown> createState() => _NmMarkdownState();
}

class _NmMarkdownState extends State<NmMarkdown> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    super.dispose();
  }

  void _resetRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _resetRecognizers();
    final blocks = NmMarkdownParser.parse(widget.content);
    final baseColor = widget.textColor ?? NmTokens.textPrimary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final block in blocks) _buildBlock(context, block, baseColor),
      ],
    );
  }

  Widget _buildBlock(BuildContext context, MdBlock block, Color color) {
    switch (block) {
      case MdParagraph(:final children):
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: _inlineText(children, color),
        );

      case MdHeading(:final level, :final children):
        final size = switch (level) {
          1 => 20.0,
          2 => 18.0,
          3 => 16.0,
          _ => 15.0,
        };
        return Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Text.rich(
            TextSpan(
              children: _toSpans(children, color),
              style: TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w700,
                color: color,
                height: 1.5,
              ),
            ),
          ),
        );

      case MdCodeBlock(:final code, :final language):
        return _codeBlock(code, language);

      case MdBlockquote(:final children):
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.only(left: 12),
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: NmTokens.borderLight, width: 3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final child in children)
                _buildBlock(context, child, NmTokens.textSecondary),
            ],
          ),
        );

      case MdListItem(:final children, :final ordered, :final index, :final checked):
        return Padding(
          padding: const EdgeInsets.only(left: 4, top: 2, bottom: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                child: checked == null
                    ? Text(
                        ordered ? '$index.' : '•',
                        style: const TextStyle(fontSize: 14, color: NmTokens.textMuted),
                      )
                    : Icon(
                        checked ? Icons.check_box : Icons.check_box_outline_blank,
                        size: 16,
                        color: checked ? NmTokens.green600 : NmTokens.textMuted,
                      ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final child in children) _buildBlock(context, child, color),
                  ],
                ),
              ),
            ],
          ),
        );

      case MdTable(:final header, :final rows):
        // **列宽必须显式给出内在宽度**。
        //
        // 这里外层套了横向滚动，Table 因此拿到**无界宽度**；而 Table 默认列宽是
        // `FlexColumnWidth`，在无界约束下解析为 0——实测 4 列表格渲染为
        // `Size(0.0, 686.0)`：宽度 0、高度 686，每个单元格逐字换行，看上去就是
        // 「表格乱满」。换成内在宽度后同一表格实测 `99.8 × 40`。
        //
        // 注意不能用 `MaxColumnWidth(Intrinsic, Fixed)`「限宽」：它的语义是取两者
        // **较大值**，实测超长单元格得到 2223px，等于没有上限。列宽按内容自适应，
        // 内容过宽时由外层横向滚动承担，这也是移动端表格的通行做法。
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Table(
            border: TableBorder.all(color: NmTokens.borderLight, width: 0.6),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            columnWidths: {
              for (var i = 0; i < header.length; i++)
                i: const IntrinsicColumnWidth(),
            },
            children: [
              TableRow(
                children: [
                  for (final cell in header)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      // **必须走 inline 解析**：单元格里是原始 markdown
                      // （`**加粗**`、`` `代码` ``、`[链接](url)`）。
                      // 之前直接用 `Text(cell)` 会把星号与反引号原样显示，
                      // 看上去就是"乱码"。
                      child: DefaultTextStyle.merge(
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                        child: _inlineText(
                          NmMarkdownParser.parseInline(cell),
                          color,
                          fontSize: 13,
                          bold: true,
                        ),
                      ),
                    ),
                ],
              ),
              for (final row in rows)
                TableRow(
                  children: [
                    for (final cell in row)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        child: _inlineText(
                          NmMarkdownParser.parseInline(cell),
                          color,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        );

      case MdRule():
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Divider(height: 1, color: NmTokens.divider),
        );
    }
  }

  /// 行内富文本。[fontSize] 供表格等场景覆盖默认字号。
  Widget _inlineText(
    List<MdInline> items,
    Color color, {
    double fontSize = 14.5,
    bool bold = false,
  }) {
    return Text.rich(
      TextSpan(
        children: _toSpans(items, color, baseBold: bold),
        style: TextStyle(
          fontSize: fontSize,
          height: 1.7,
          color: color,
          fontWeight: bold ? FontWeight.w600 : null,
        ),
      ),
    );
  }

  /// 递归把行内节点转成 span。
  List<InlineSpan> _toSpans(List<MdInline> items, Color color, {bool baseBold = false}) {
    final spans = <InlineSpan>[];
    for (final item in items) {
      switch (item) {
        case MdText(:final text):
          spans.add(TextSpan(text: text));
        case MdCodeSpan(:final code):
          spans.add(
            TextSpan(
              text: code,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                backgroundColor: NmTokens.bgSoft,
              ),
            ),
          );
        case MdStrong(:final children):
          spans.add(
            TextSpan(
              children: _toSpans(children, color),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          );
        case MdEmphasis(:final children):
          spans.add(
            TextSpan(
              children: _toSpans(children, color),
              style: const TextStyle(fontStyle: FontStyle.italic),
            ),
          );
        case MdStrike(:final children):
          spans.add(
            TextSpan(
              children: _toSpans(children, color),
              style: const TextStyle(decoration: TextDecoration.lineThrough),
            ),
          );
        case MdLink(:final children, :final href):
          spans.add(
            TextSpan(
              children: _toSpans(children, color),
              style: const TextStyle(
                color: NmTokens.primary,
                decoration: TextDecoration.underline,
                decorationColor: NmTokens.primary,
              ),
              recognizer: _recognizerFor(href),
            ),
          );
        case MdLineBreak():
          spans.add(const TextSpan(text: '\n'));
      }
    }
    return spans;
  }

  TapGestureRecognizer? _recognizerFor(String href) {
    final open = widget.onOpenLink;
    if (open == null) return null;
    final recognizer = TapGestureRecognizer()..onTap = () => open(href);
    _recognizers.add(recognizer);
    return recognizer;
  }

  Widget _codeBlock(String code, String language) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: NmTokens.bgSoft,
        borderRadius: BorderRadius.circular(NmTokens.radiusMd),
        border: Border.all(color: NmTokens.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
            child: Row(
              children: [
                Text(
                  language,
                  style: const TextStyle(fontSize: 11, color: NmTokens.textMuted),
                ),
                const Spacer(),
                if (widget.onCopyCode != null)
                  TextButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: code));
                      widget.onCopyCode!(code);
                    },
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('复制代码', style: TextStyle(fontSize: 11)),
                  ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Text(
                code,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.6,
                  fontFamily: 'monospace',
                  color: NmTokens.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
