import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/markdown_parser.dart';
import 'package:nevermiss_mobile/ui/nm_markdown.dart';

/// 回归：表格单元格里的行内标记必须被**解析**，不能原样显示。
///
/// 真实缺陷（维护者反馈）：AI 输出表格时"一输出就出现乱码"。
/// 根因是单元格存的是原始 markdown 文本（`**加粗**`、`` `代码` ``、
/// `[文字](url)`），而渲染处用了 `Text(cell)` 直接输出——
/// 星号与反引号就那样显示出来了。
///
/// 因此断言必须落在**渲染出来的文字**上，而不是"表格存在"。
void main() {
  group('表格解析', () {
    test('表头与数据行被拆成单元格', () {
      const md = '| 名称 | 说明 |\n| --- | --- |\n| A | B |\n';
      final blocks = NmMarkdownParser.parse(md);
      expect(blocks, hasLength(1));
      final table = blocks.first as MdTable;
      expect(table.header, ['名称', '说明']);
      expect(table.rows, [
        ['A', 'B']
      ]);
    });

    test('分隔行的各种写法都能识别', () {
      for (final divider in [
        '| --- | --- |',
        '| --- | --- | --- |',
        '|---|---|',
        '| :--- | ---: |',
      ]) {
        final md = '| A | B |\n$divider\n| 1 | 2 |\n';
        final blocks = NmMarkdownParser.parse(md);
        expect(blocks.first, isA<MdTable>(),
            reason: '分隔行 `$divider` 应被识别为表格');
      }
    });

    test('单元格保留原始行内标记（由渲染层负责解析）', () {
      const md = '| 名称 |\n| --- |\n| **重要** |\n';
      final t = NmMarkdownParser.parse(md).first as MdTable;
      expect(t.rows.first.first, '**重要**',
          reason: '解析器保存原文；渲染层必须调用 parseInline 处理它');
    });
  });

  group('表格渲染', () {
    Future<void> pumpTable(WidgetTester tester, String md) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: NmMarkdown(content: md),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('单元格内的加粗标记不显示星号', (tester) async {
      await pumpTable(
        tester,
        '| 名称 | 负责人 |\n| --- | --- |\n| **重要任务** | 张三 |\n',
      );

      // 文字应显示为「重要任务」，而不是「**重要任务**」。
      expect(find.textContaining('**'), findsNothing,
          reason: '表格里不得出现原始 markdown 星号——这正是"乱码"的表现');
      expect(find.textContaining('重要任务'), findsWidgets);
    });

    testWidgets('单元格内的代码标记不显示反引号', (tester) async {
      await pumpTable(
        tester,
        '| 项 | 值 |\n| --- | --- |\n| 格式 | `docx` |\n',
      );

      expect(find.textContaining('`'), findsNothing,
          reason: '表格里不得出现原始反引号');
      expect(find.textContaining('docx'), findsWidgets);
    });

    testWidgets('单元格内的链接显示文字而非 markdown 语法', (tester) async {
      await pumpTable(
        tester,
        '| 项 | 链接 |\n| --- | --- |\n| 文档 | [点这里](https://example.com) |\n',
      );

      expect(find.textContaining('](http'), findsNothing,
          reason: '不得显示链接的 markdown 语法');
      expect(find.textContaining('点这里'), findsWidgets);
    });

    testWidgets('整张表格渲染为 Table 组件', (tester) async {
      await pumpTable(tester, '| A | B |\n| --- | --- |\n| 1 | 2 |\n');
      expect(find.byType(Table), findsOneWidget);
    });

    /// 回归（维护者反馈「表格渲染依旧乱满」）：
    /// 表格外层是**横向滚动**，Table 因此拿到无界宽度；而 Table 默认列宽是
    /// `FlexColumnWidth`，在无界约束下会塌成 **0 宽**——实测 4 列表格渲染为
    /// `Size(0.0, 686.0)`，每个单元格逐字换行，看上去就是"乱满"。
    ///
    /// 断言必须落在**实际尺寸**上：只断言"Table 存在"无法发现塌陷。
    testWidgets('多列表格不得塌成零宽（回归：表格乱满）', (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);

      await pumpTable(
        tester,
        '| 名称 | 负责人 | 截止时间 | 状态 |\n'
        '| --- | --- | --- | --- |\n'
        '| 接口联调与联测 | 张三 | 2026-10-01 18:00 | 进行中 |\n'
        '| 需求评审 | 李四 | 2026-10-02 | 待开始 |\n',
      );

      final size = tester.getSize(find.byType(Table));
      expect(size.width, greaterThan(0),
          reason: '列宽塌成 0 时单元格会逐字换行——这正是"表格乱满"的根因');
      // 4 列内容需要真实宽度；远小于一个字符宽即说明仍然塌陷。
      expect(size.width, greaterThan(120), reason: '表格宽度必须容纳多列内容');
      // 塌陷时高度会异常膨胀（逐字换行），这里卡住上界。
      expect(size.height, lessThan(400),
          reason: '逐字换行会让高度异常膨胀，是塌陷的副作用');
    });

    testWidgets('超长单元格不塌陷，宽度由外层横向滚动承担', (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);

      final long = '这是一个非常长的单元格内容' * 12;
      await pumpTable(tester, '| 说明 |\n| --- |\n| $long |\n');

      final size = tester.getSize(find.byType(Table));
      // 内在宽度：必须 > 0 且为单行高度（不逐字换行）。
      expect(size.width, greaterThan(120), reason: '长内容不得塌成零宽');
      expect(size.height, lessThan(120),
          reason: '列宽自适应后应保持单行，而不是逐字换行撑高');
      // 横向可滚动，因此超宽是允许的——这正是外层 ScrollView 的职责。
      expect(find.byType(SingleChildScrollView), findsWidgets);
    });
  });
}
