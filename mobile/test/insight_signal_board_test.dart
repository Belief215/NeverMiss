import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/features/insights/insights_page.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';

void main() {
  testWidgets('真实洞察页无渲染异常且信号板可见', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: InsightsPage(client: NmClient())));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull, reason: '不得有渲染异常');
    final boards = find.byWidgetPredicate((w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).color == const Color(0xFF7E22CE));
    expect(boards, findsOneWidget, reason: '信号板必须渲染');
    final r = tester.getRect(boards);
    expect(r.width > 300, isTrue, reason: '信号板应撑满宽度，实际 ${r.width}');
    expect(r.height > 80, isTrue, reason: '信号板应有高度，实际 ${r.height}');
  });
}
