/// 受约束的 Markdown 解析器。对应 `frontend/src/components/ChatSheet/markdown.js`。
///
/// **为什么自己写而不是引入通用 Markdown 包**：这里的安全属性是硬契约，必须
/// 精确可控，而不是依赖第三方包的默认行为再打补丁。三条必须与 H5 等价：
///
/// 1. **不渲染原始 HTML**（`html: false`）。`<script>` 之类一律按字面文本显示。
/// 2. **链接只允许 `http://` / `https://` / `mailto:`**。其他 scheme（`javascript:`、
///    `data:`、`vbscript:`、`file:`）不产生链接节点，退化为纯文本。
/// 3. **图片不加载**。`![alt](url)` 只输出 alt 文本，绝不发起任何网络请求——
///    否则模型输出可以把用户 IP 暴露给任意外部主机。
///
/// 解析与渲染分离，使上述属性可以在没有 widget 环境的情况下被单测覆盖。
library;

/// 行内节点。
sealed class MdInline {
  const MdInline();
}

class MdText extends MdInline {
  const MdText(this.text);
  final String text;
}

class MdCodeSpan extends MdInline {
  const MdCodeSpan(this.code);
  final String code;
}

class MdStrong extends MdInline {
  const MdStrong(this.children);
  final List<MdInline> children;
}

class MdEmphasis extends MdInline {
  const MdEmphasis(this.children);
  final List<MdInline> children;
}

class MdStrike extends MdInline {
  const MdStrike(this.children);
  final List<MdInline> children;
}

class MdLink extends MdInline {
  const MdLink(this.children, this.href);
  final List<MdInline> children;
  final String href;
}

class MdLineBreak extends MdInline {
  const MdLineBreak();
}

/// 块级节点。
sealed class MdBlock {
  const MdBlock();
}

class MdParagraph extends MdBlock {
  const MdParagraph(this.children);
  final List<MdInline> children;
}

class MdHeading extends MdBlock {
  const MdHeading(this.level, this.children);
  final int level;
  final List<MdInline> children;
}

class MdCodeBlock extends MdBlock {
  const MdCodeBlock(this.code, this.language);
  final String code;
  final String language;
}

class MdBlockquote extends MdBlock {
  const MdBlockquote(this.children);
  final List<MdBlock> children;
}

class MdListItem extends MdBlock {
  const MdListItem({
    required this.children,
    required this.ordered,
    required this.index,
    required this.checked,
  });

  final List<MdBlock> children;
  final bool ordered;
  final int index;

  /// 任务列表勾选态；非任务列表为 null。
  final bool? checked;
}

class MdTable extends MdBlock {
  const MdTable(this.header, this.rows);

  /// 表头是**一行**单元格。
  final List<String> header;
  final List<List<String>> rows;
}

class MdRule extends MdBlock {
  const MdRule();
}

class NmMarkdownParser {
  /// 允许的链接 scheme。与 H5 的 `validateLink` 覆盖范围一致。
  static final RegExp _allowedScheme = RegExp(r'^(https?://|mailto:)', caseSensitive: false);

  /// 链接合法性：scheme 在白名单内。
  ///
  /// 刻意不在这里做“相对路径”放行——模型输出不应产生站内跳转，
  /// H5 也只放行绝对 http(s) 与 mailto。
  static bool isAllowedLink(String url) => _allowedScheme.hasMatch(url.trim());

  /// 解析行内标记。表格单元格里存的是**原始 markdown 文本**
  /// （`**加粗**`、`` `代码` ``、`[链接](url)`），渲染时必须走这里，
  /// 否则会原样显示星号与反引号——看上去就是"乱码"。
  static List<MdInline> parseInline(String source) => _parseInline(source);

  static List<MdBlock> parse(String source) {
    final lines = source.replaceAll('\r\n', '\n').split('\n');
    final blocks = <MdBlock>[];
    var i = 0;

    while (i < lines.length) {
      final line = lines[i];

      // 围栏代码块
      final fence = RegExp(r'^\s*```(.*)$').firstMatch(line);
      if (fence != null) {
        final language = fence.group(1)!.trim().split(RegExp(r'\s+')).first;
        final buffer = <String>[];
        i++;
        while (i < lines.length && !RegExp(r'^\s*```').hasMatch(lines[i])) {
          buffer.add(lines[i]);
          i++;
        }
        if (i < lines.length) i++; // 跳过结束围栏
        blocks.add(MdCodeBlock(
          buffer.join('\n'),
          language.isEmpty ? 'text' : language,
        ));
        continue;
      }

      // 分隔线
      if (RegExp(r'^\s*([-*_])\s*(\1\s*){2,}$').hasMatch(line)) {
        blocks.add(const MdRule());
        i++;
        continue;
      }

      // 标题
      final heading = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(line);
      if (heading != null) {
        blocks.add(MdHeading(
          heading.group(1)!.length,
          _parseInline(heading.group(2)!),
        ));
        i++;
        continue;
      }

      // 引用块
      if (RegExp(r'^\s*>\s?').hasMatch(line)) {
        final buffer = <String>[];
        while (i < lines.length && RegExp(r'^\s*>\s?').hasMatch(lines[i])) {
          buffer.add(lines[i].replaceFirst(RegExp(r'^\s*>\s?'), ''));
          i++;
        }
        blocks.add(MdBlockquote(parse(buffer.join('\n'))));
        continue;
      }

      // 表格：表头行 + 分隔行
      if (line.contains('|') && i + 1 < lines.length && _isTableDivider(lines[i + 1])) {
        final header = _splitRow(line);
        i += 2;
        final rows = <List<String>>[];
        while (i < lines.length && lines[i].contains('|') && lines[i].trim().isNotEmpty) {
          rows.add(_splitRow(lines[i]));
          i++;
        }
        blocks.add(MdTable(header, rows));
        continue;
      }

      // 列表
      final listMatch = RegExp(r'^(\s*)([-*+]|\d+[.)])\s+(.*)$').firstMatch(line);
      if (listMatch != null) {
        final ordered = RegExp(r'^\d').hasMatch(listMatch.group(2)!);
        final items = <MdListItem>[];
        var index = 1;
        while (i < lines.length) {
          final m = RegExp(r'^(\s*)([-*+]|\d+[.)])\s+(.*)$').firstMatch(lines[i]);
          if (m == null) break;
          var text = m.group(3)!;
          // 任务列表 - [ ] / - [x]
          bool? checked;
          final task = RegExp(r'^\[([ xX])\]\s+(.*)$').firstMatch(text);
          if (task != null) {
            checked = task.group(1)!.toLowerCase() == 'x';
            text = task.group(2)!;
          }
          items.add(MdListItem(
            children: [MdParagraph(_parseInline(text))],
            ordered: ordered,
            index: index++,
            checked: checked,
          ));
          i++;
        }
        blocks.addAll(items);
        continue;
      }

      // 空行
      if (line.trim().isEmpty) {
        i++;
        continue;
      }

      // 段落：连续非空行，`breaks: true` 使单个换行成为硬换行
      final paragraph = <String>[];
      while (i < lines.length &&
          lines[i].trim().isNotEmpty &&
          !RegExp(r'^\s*```').hasMatch(lines[i]) &&
          !RegExp(r'^(#{1,6})\s+').hasMatch(lines[i]) &&
          !RegExp(r'^\s*>\s?').hasMatch(lines[i]) &&
          RegExp(r'^(\s*)([-*+]|\d+[.)])\s+').firstMatch(lines[i]) == null) {
        paragraph.add(lines[i]);
        i++;
      }
      blocks.add(MdParagraph(_parseInline(paragraph.join('\n'))));
    }

    return blocks;
  }

  static bool _isTableDivider(String line) =>
      RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$').hasMatch(line);

  static List<String> _splitRow(String line) {
    var s = line.trim();
    if (s.startsWith('|')) s = s.substring(1);
    if (s.endsWith('|')) s = s.substring(0, s.length - 1);
    return s.split('|').map((c) => c.trim()).toList();
  }

  /// 行内解析。
  ///
  /// 顺序有讲究：先处理代码 span（其内容不再解析任何标记），再处理图片
  /// （必须降级为文本），最后才是链接与强调。
  static List<MdInline> _parseInline(String text) {
    final out = <MdInline>[];
    final buffer = StringBuffer();

    void flush() {
      if (buffer.isNotEmpty) {
        out.add(MdText(buffer.toString()));
        buffer.clear();
      }
    }

    var i = 0;
    while (i < text.length) {
      final rest = text.substring(i);

      // 代码 span：内容原样保留，不解析内部标记。
      if (rest.startsWith('`')) {
        final end = rest.indexOf('`', 1);
        if (end > 0) {
          flush();
          out.add(MdCodeSpan(rest.substring(1, end)));
          i += end + 1;
          continue;
        }
      }

      // 图片：**只输出 alt 文本**，绝不产生任何可加载 URL。
      if (rest.startsWith('![')) {
        final m = RegExp(r'^!\[([^\]]*)\]\(([^)]*)\)').firstMatch(rest);
        if (m != null) {
          flush();
          final alt = m.group(1)!;
          out.add(MdText(alt.isEmpty ? '图片' : alt));
          i += m.group(0)!.length;
          continue;
        }
      }

      // 链接
      if (rest.startsWith('[')) {
        final m = RegExp(r'^\[([^\]]*)\]\(([^)]*)\)').firstMatch(rest);
        if (m != null) {
          final href = m.group(2)!.trim();
          flush();
          if (isAllowedLink(href)) {
            out.add(MdLink(_parseInline(m.group(1)!), href));
          } else {
            // 不允许的 scheme：退化为纯文本，不产生链接节点。
            out.add(MdText('${m.group(1)!} ($href)'));
          }
          i += m.group(0)!.length;
          continue;
        }
      }

      // 自动链接（linkify）：裸 http(s):// 与 mailto:
      final auto = RegExp(r'^(https?://[^\s<>()]+|mailto:[^\s<>()]+)').firstMatch(rest);
      if (auto != null) {
        flush();
        out.add(MdLink([MdText(auto.group(0)!)], auto.group(0)!));
        i += auto.group(0)!.length;
        continue;
      }

      // 粗体
      if (rest.startsWith('**') || rest.startsWith('__')) {
        final marker = rest.substring(0, 2);
        final end = rest.indexOf(marker, 2);
        if (end > 0) {
          flush();
          out.add(MdStrong(_parseInline(rest.substring(2, end))));
          i += end + 2;
          continue;
        }
      }

      // 删除线
      if (rest.startsWith('~~')) {
        final end = rest.indexOf('~~', 2);
        if (end > 0) {
          flush();
          out.add(MdStrike(_parseInline(rest.substring(2, end))));
          i += end + 2;
          continue;
        }
      }

      // 斜体（单标记，避免与 ** 冲突）
      if (rest.startsWith('*') || rest.startsWith('_')) {
        final marker = rest[0];
        final end = rest.indexOf(marker, 1);
        if (end > 0) {
          flush();
          out.add(MdEmphasis(_parseInline(rest.substring(1, end))));
          i += end + 1;
          continue;
        }
      }

      // 硬换行（breaks: true）
      if (rest.startsWith('\n')) {
        flush();
        out.add(const MdLineBreak());
        i++;
        continue;
      }

      buffer.write(text[i]);
      i++;
    }

    flush();
    return out;
  }
}
