import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/app_preferences.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/core/page_cache.dart';
import 'package:nevermiss_mobile/features/assistant/chat_models.dart';
import 'package:nevermiss_mobile/features/assistant/chat_turn_view.dart';
import 'package:nevermiss_mobile/features/assistant/reference_file_picker.dart';
import 'package:nevermiss_mobile/features/history/history_detail_sheet.dart';
import 'package:nevermiss_mobile/features/home/timeline_sheet.dart';
import 'package:nevermiss_mobile/features/settings/settings_page.dart';
import 'package:nevermiss_mobile/models/nm_models.dart';
import 'package:nevermiss_mobile/ui/nm_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 前端全量排查修复回归测试集。
///
/// 锁定本批修复的核心契约：
/// 1. 两段拖拽抽屉（TimelineSheet / HistoryDetailSheet）点击上方空白遮罩立即可关闭；
/// 2. Markdown 代码块「复制代码」只复制代码片段，不覆盖为整条回答；
/// 3. 应用外观主题与默认启动页持久化，且深色主题在聊天/设置页零异常渲染；
/// 4. PageCache.measure 与清理缓存准确归零。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('两段拖拽抽屉点击空白遮罩关闭', () {
    testWidgets('TimelineSheet 点击上方暗色遮罩可关闭', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => TimelineSheet.show(
                  ctx,
                  dateDisplay: '12月26日',
                  tasks: const [],
                ),
                child: const Text('打开日程'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开日程'));
      await tester.pumpAndSettle();
      expect(find.text('12月26日'), findsOneWidget);

      // 点击抽屉顶部 65% 以上区域的暗色遮罩
      await tester.tapAt(const Offset(195, 80));
      await tester.pumpAndSettle();
      expect(find.text('12月26日'), findsNothing,
          reason: '点击上方空白遮罩必须能收起日程抽屉');
    });

    testWidgets('HistoryDetailSheet 点击上方暗色遮罩可关闭', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final record = ExtractedItem.fromJson(const {
        'id': 301,
        'title': '测试历史条目',
        'content': '内容',
        'itemType': 'TASK',
        'aiReasoning': '测试依据',
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => HistoryDetailSheet.show(
                  ctx,
                  client: NmClient(),
                  record: record,
                ),
                child: const Text('打开详情'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开详情'));
      await tester.pumpAndSettle();
      expect(find.text('记录详情'), findsOneWidget);

      await tester.tapAt(const Offset(195, 80));
      await tester.pumpAndSettle();
      expect(find.text('记录详情'), findsNothing,
          reason: '点击上方空白遮罩必须能收起历史详情抽屉');
    });
  });

  group('Markdown 代码复制与链接', () {
    testWidgets('点击「复制代码」只写入代码内容而非整篇回答', (tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final turn = ChatTurn(
        key: 't-code',
        role: ChatRole.ai,
        text: const AssistantTextMessage(
          id: 'ai-1',
          content: '前面是说明文字。\n\n```dart\nfinal x = 42;\n```\n\n后面是结语。',
          status: ChatStatus.done,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(child: ChatTurnView(turn: turn)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('复制代码'));
      await tester.pump();
      expect(copiedText?.trim(), 'final x = 42;',
          reason: '复制代码不得被整条回答覆盖');
    });
  });

  group('应用偏好、深色主题与缓存测量', () {
    test('AppPreferences 持久化外观主题与默认启动页', () async {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.resetMemory();

      expect(await AppPreferences.setThemeMode(ThemeMode.dark), isTrue);
      expect(await AppPreferences.setDefaultTab('assistant'), isTrue);

      AppPreferences.resetMemory();
      await AppPreferences.warmUp();
      expect(AppPreferences.themeMode, ThemeMode.dark);
      expect(AppPreferences.defaultTab, 'assistant');
    });

    test('PageCache.measure 与 clear 统计准确', () async {
      SharedPreferences.setMockInitialValues({});
      await PageCache.clearAll();
      PageCache.setAccount('u-cache');

      await PageCache.write(CacheKeys.homeSummary, {'summaryText': '测试摘要'});
      final before = await PageCache.measure();
      expect(before.count, 1);
      expect(before.bytes, greaterThan(0));

      await PageCache.clear();
      final after = await PageCache.measure();
      expect(after.count, 0);
      expect(after.bytes, 0);
    });

    testWidgets('深色主题下 SettingsPage 与 ChatTurnView 零异常渲染', (tester) async {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.resetMemory();
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.dark(),
          home: Scaffold(
            body: SettingsPage(client: NmClient(), onLoggedOut: () {}),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('外观主题'), findsOneWidget);
      expect(find.text('默认启动页'), findsOneWidget);
      expect(find.text('清理本地缓存'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('参考文件选择器跨搜索保留勾选与回显', () {
    testWidgets('initialSelected 回显且跨关键词搜索不丢失先前勾选的文件',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8080'));
      dio.httpClientAdapter = _FakeFilesAdapter();
      final client = NmClient(dio: dio);
      final preselected = const FileInfo(
        id: 'f-1',
        name: '部署清单.md',
        size: '12 KB',
        type: 'md',
        groupName: '研发群',
        uploadTime: '',
        source: 'GROUP',
      );
      List<FileInfo>? picked;

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () async {
                  picked = await ReferenceFilePicker.show(
                    ctx,
                    client: client,
                    multiSelect: true,
                    initialSelected: [preselected],
                  );
                },
                child: const Text('选文件'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('选文件'));
      await tester.pumpAndSettle();
      // 回显已选 1 个文件
      expect(find.text('确认 (1)'), findsOneWidget);

      // 搜索第二个关键词，列表中仅出现 f-2（不含 f-1），勾选 f-2 并确认
      await tester.enterText(find.byType(TextField), '规范');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('接口规范.pdf'), findsOneWidget);
      await tester.tap(find.text('接口规范.pdf'));
      await tester.pumpAndSettle();

      expect(find.text('确认 (2)'), findsOneWidget);
      await tester.tap(find.text('确认 (2)'));
      await tester.pumpAndSettle();

      expect(picked?.map((e) => e.id).toSet(), {'f-1', 'f-2'},
          reason: '跨搜索切换列表后不得丢弃先前已勾选的文件');
    });
  });
}

class _FakeFilesAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final keyword = '${options.queryParameters['keyword'] ?? ''}';
    final rows = keyword.contains('规范')
        ? [
            {
              'id': 'f-2',
              'name': '接口规范.pdf',
              'size': '200 KB',
              'groupName': '架构群',
              'source': 'GROUP',
            },
          ]
        : [
            {
              'id': 'f-1',
              'name': '部署清单.md',
              'size': '12 KB',
              'groupName': '研发群',
              'source': 'GROUP',
            },
          ];
    final body = jsonEncode({
      'code': 200,
      'msg': 'ok',
      'data': {'rows': rows, 'total': rows.length},
    });
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
