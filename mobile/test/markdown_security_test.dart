import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/markdown_parser.dart';

/// Markdown 安全契约。三条必须与 H5 `markdown.js` 行为等价：
/// 不渲染原始 HTML、链接 scheme 白名单、图片不加载。
void main() {
  group('链接 scheme 白名单', () {
    test('放行 http / https / mailto', () {
      expect(NmMarkdownParser.isAllowedLink('http://a.com'), isTrue);
      expect(NmMarkdownParser.isAllowedLink('https://a.com'), isTrue);
      expect(NmMarkdownParser.isAllowedLink('mailto:a@b.com'), isTrue);
      expect(NmMarkdownParser.isAllowedLink('HTTPS://A.COM'), isTrue, reason: 'scheme 大小写不敏感');
    });

    test('拒绝危险 scheme', () {
      for (final bad in [
        'javascript:alert(1)',
        'data:text/html;base64,PHNjcmlwdD4=',
        'vbscript:msgbox(1)',
        'file:///etc/passwd',
        'ftp://a.com',
        '//evil.com',
      ]) {
        expect(NmMarkdownParser.isAllowedLink(bad), isFalse, reason: '$bad 必须被拒绝');
      }
    });

    test('危险 scheme 链接退化为纯文本，不产生链接节点', () {
      final blocks = NmMarkdownParser.parse('[点我](javascript:alert(1))');
      final para = blocks.single as MdParagraph;
      expect(para.children.whereType<MdLink>(), isEmpty,
          reason: '不得生成任何链接节点');
      final text = para.children.whereType<MdText>().map((t) => t.text).join();
      expect(text, contains('点我'));
    });

    test('合法链接生成链接节点并保留 href', () {
      final blocks = NmMarkdownParser.parse('[官网](https://nevermiss.dev)');
      final para = blocks.single as MdParagraph;
      final link = para.children.whereType<MdLink>().single;
      expect(link.href, 'https://nevermiss.dev');
    });
  });

  group('图片不加载', () {
    test('图片降级为 alt 文本，不产生链接', () {
      final blocks = NmMarkdownParser.parse('![追踪像素](https://evil.com/px.png)');
      final para = blocks.single as MdParagraph;
      expect(para.children.whereType<MdLink>(), isEmpty,
          reason: '图片绝不能变成可加载的链接');
      final text = para.children.whereType<MdText>().map((t) => t.text).join();
      expect(text, '追踪像素');
      expect(text, isNot(contains('evil.com')),
          reason: '不得把外部 URL 输出为可见/可点击内容');
    });

    test('无 alt 的图片显示占位而非 URL', () {
      final blocks = NmMarkdownParser.parse('![](https://evil.com/a.png)');
      final para = blocks.single as MdParagraph;
      final text = para.children.whereType<MdText>().map((t) => t.text).join();
      expect(text, '图片');
      expect(text, isNot(contains('evil.com')));
    });
  });

  group('原始 HTML 不作为标记', () {
    test('script 标签保持字面文本', () {
      final blocks = NmMarkdownParser.parse('<script>alert(1)</script>');
      // 不产生任何可执行/HTML 节点；文本原样保留。
      final text = _flatten(blocks);
      expect(text, contains('<script>'));
      expect(blocks.whereType<MdLink>(), isEmpty);
    });

    test('img 标签不会变成图片或链接', () {
      final blocks = NmMarkdownParser.parse('<img src="https://evil.com/x.png">');
      expect(blocks.whereType<MdLink>(), isEmpty);
      expect(_flatten(blocks), contains('<img'));
    });

    test('行内事件属性不被特殊处理', () {
      final blocks = NmMarkdownParser.parse('<a href="#" onclick="evil()">x</a>');
      expect(blocks.whereType<MdLink>(), isEmpty);
    });
  });

  group('常规语法仍正常', () {
    test('代码 span 内容不解析内部标记', () {
      final blocks = NmMarkdownParser.parse('`**not bold**`');
      final para = blocks.single as MdParagraph;
      final code = para.children.whereType<MdCodeSpan>().single;
      expect(code.code, '**not bold**');
    });

    test('围栏代码块保留语言与内容', () {
      final blocks = NmMarkdownParser.parse('```dart\nvoid main() {}\n```');
      final code = blocks.single as MdCodeBlock;
      expect(code.language, 'dart');
      expect(code.code, 'void main() {}');
    });

    test('粗体 / 斜体 / 删除线', () {
      final para = NmMarkdownParser.parse('**粗** *斜* ~~删~~').single as MdParagraph;
      expect(para.children.whereType<MdStrong>(), hasLength(1));
      expect(para.children.whereType<MdEmphasis>(), hasLength(1));
      expect(para.children.whereType<MdStrike>(), hasLength(1));
    });

    test('标题层级', () {
      final h = NmMarkdownParser.parse('### 三级').single as MdHeading;
      expect(h.level, 3);
    });

    test('任务列表勾选态', () {
      final items = NmMarkdownParser.parse('- [x] 已完成\n- [ ] 未完成');
      final list = items.whereType<MdListItem>().toList();
      expect(list, hasLength(2));
      expect(list[0].checked, isTrue);
      expect(list[1].checked, isFalse);
    });

    test('有序列表编号', () {
      final items = NmMarkdownParser.parse('1. 甲\n2. 乙').whereType<MdListItem>().toList();
      expect(items[0].ordered, isTrue);
      expect(items[0].index, 1);
      expect(items[1].index, 2);
    });

    test('表格', () {
      final t = NmMarkdownParser.parse('| A | B |\n| --- | --- |\n| 1 | 2 |').single as MdTable;
      expect(t.header, ['A', 'B']);
      expect(t.rows.first, ['1', '2']);
    });

    test('引用块递归解析', () {
      final q = NmMarkdownParser.parse('> 引用内容').single as MdBlockquote;
      expect(q.children.whereType<MdParagraph>(), hasLength(1));
    });

    test('自动链接识别裸 URL', () {
      final para = NmMarkdownParser.parse('见 https://a.com/x').single as MdParagraph;
      final link = para.children.whereType<MdLink>().single;
      expect(link.href, 'https://a.com/x');
    });
  });
}

/// 把块级节点里的纯文本拼起来，便于断言“不产生危险节点”。
String _flatten(List<MdBlock> blocks) {
  final sb = StringBuffer();
  void walkInline(List<MdInline> items) {
    for (final it in items) {
      switch (it) {
        case MdText(:final text):
          sb.write(text);
        case MdCodeSpan(:final code):
          sb.write(code);
        case MdStrong(:final children):
          walkInline(children);
        case MdEmphasis(:final children):
          walkInline(children);
        case MdStrike(:final children):
          walkInline(children);
        case MdLink(:final children):
          walkInline(children);
        case MdLineBreak():
          sb.write('\n');
      }
    }
  }

  for (final b in blocks) {
    switch (b) {
      case MdParagraph(:final children):
        walkInline(children);
      case MdHeading(:final children):
        walkInline(children);
      case MdCodeBlock(:final code):
        sb.write(code);
      case MdBlockquote(:final children):
        sb.write(_flatten(children));
      case MdListItem(:final children):
        sb.write(_flatten(children));
      case MdTable(:final header, :final rows):
        sb.write(header.join(' '));
        for (final r in rows) {
          sb.write(r.join(' '));
        }
      case MdRule():
        break;
    }
  }
  return sb.toString();
}
