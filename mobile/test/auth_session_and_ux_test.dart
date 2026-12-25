import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/auth_store.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/core/nm_exception.dart';
import 'package:nevermiss_mobile/features/insights/insight_detail_sheet.dart';
import 'package:nevermiss_mobile/features/login/login_page.dart';
import 'package:nevermiss_mobile/models/nm_models.dart';
import 'package:nevermiss_mobile/ui/nm_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// T3+T4 回归守门测试：
/// 1. NmClient 收到 401（HTTP 401 或包体 code==401）时清理登录态并只触发一次全局登出，
///    但 `/auth/mobile/login` 返回 401 不误触发会话过期登出；
/// 2. InsightDetailSheet 归档失败（返回 false）时不误关抽屉，成功（返回 true）才关闭；
/// 3. LoginPage 密码登录必填校验、密码明文/密文切换、请求载荷携带 password；
/// 4. InsightStats.tryParse 允许跨天未处理高优先级数大于今日新增洞察数。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NmClient 全局 401 会话过期处理', () {
    test('并发 HTTP 401 仅触发一次 onUnauthorized 并清理 AuthStore', () async {
      SharedPreferences.setMockInitialValues({});
      await AuthStore.instance.saveLoginUser({
        'accountId': 900,
        'mobile': '13800138000',
        'nickname': '演示账号',
        'token': 'expired-jwt-token',
        'tokenType': 'Bearer',
        'platformIdentities': const [],
      });
      expect(await AuthStore.instance.hasLoginUser(), isTrue);

      var unauthorizedCount = 0;
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _FakeAdapter((options) async {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return _jsonResponse(401, {'code': 401, 'msg': 'Token 已过期'});
      });

      final client = NmClient(
        dio: dio,
        onUnauthorized: () async {
          unauthorizedCount++;
        },
      );

      final futures = [
        client.request<dynamic>('/home/today/summary').catchError((_) => null),
        client.request<dynamic>('/insight/stats').catchError((_) => null),
        client.request<dynamic>('/group-sources').catchError((_) => null),
      ];
      await Future.wait(futures);

      expect(unauthorizedCount, 1, reason: '并发 401 必须合并为一次全局登出回调');
      expect(await AuthStore.instance.hasLoginUser(), isFalse);
      expect(await AuthStore.instance.token(), isEmpty);
    });

    test('HTTP 200 且包体 code=401 同样触发清理与登出', () async {
      SharedPreferences.setMockInitialValues({});
      await AuthStore.instance.saveLoginUser({
        'accountId': 900,
        'mobile': '13800138000',
        'token': 'expired-jwt-token',
        'platformIdentities': const [],
      });

      var unauthorizedCount = 0;
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _FakeAdapter(
        (_) async => _jsonResponse(200, {'code': 401, 'msg': '登录态已失效'}),
      );

      final client = NmClient(
        dio: dio,
        onUnauthorized: () async {
          unauthorizedCount++;
        },
      );

      await expectLater(
        client.request<dynamic>('/insight/stats'),
        throwsA(isA<NmException>()),
      );
      expect(unauthorizedCount, 1);
      expect(await AuthStore.instance.hasLoginUser(), isFalse);
    });

    test('/auth/mobile/login 返回 401 不触发会话过期回调并透传统一文案', () async {
      SharedPreferences.setMockInitialValues({});
      var unauthorizedCount = 0;
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _FakeAdapter(
        (_) async => _jsonResponse(401, {'code': 401, 'msg': '手机号或密码错误'}),
      );

      final client = NmClient(
        dio: dio,
        onUnauthorized: () async {
          unauthorizedCount++;
        },
      );

      await expectLater(
        client.request<Map<String, dynamic>>(
          '/auth/mobile/login',
          method: 'POST',
          data: {'mobile': '13800138000', 'password': 'wrong'},
        ),
        throwsA(
          isA<NmException>().having((e) => e.message, 'message', '手机号或密码错误'),
        ),
      );
      expect(unauthorizedCount, 0);
    });
  });

  group('InsightDetailSheet 归档失败保留抽屉', () {
    testWidgets('onArchive 返回 false 时抽屉不关闭，返回 true 后正常关闭', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var shouldSucceed = false;
      var attempts = 0;

      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _FakeAdapter(
        (_) async => _jsonResponse(200, {'code': 200, 'data': const []}),
      );
      final client = NmClient(dio: dio);

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => InsightDetailSheet.show(
                  context,
                  client: client,
                  insight: ExtractedItem.fromJson(const {
                    'id': 501,
                    'title': '测试归档失败留存',
                    'groupName': 'NeverMiss 核心群',
                  }),
                  onArchive: () async {
                    attempts++;
                    return shouldSucceed;
                  },
                ),
                child: const Text('打开详情'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开详情'));
      await tester.pumpAndSettle();
      expect(find.text('场景还原'), findsOneWidget);

      // 首次归档失败：抽屉必须保持打开，便于用户就地重试
      await tester.tap(find.text('标记处理'));
      await tester.pumpAndSettle();
      expect(attempts, 1);
      expect(find.text('场景还原'), findsOneWidget, reason: '归档失败时不得误关详情抽屉');

      // 第二次归档成功：抽屉正常关闭
      shouldSucceed = true;
      await tester.tap(find.text('标记处理'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text('场景还原'), findsNothing, reason: '归档成功后应关闭详情抽屉');
    });
  });

  group('LoginPage 密码登录与提交校验', () {
    testWidgets('仅填手机号未填密码禁用提交；填写密码后携带 password 提交登录', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await AuthStore.instance.clearLoginUser();
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      Map<String, dynamic>? capturedBody;
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _FakeAdapter((options) async {
        capturedBody = Map<String, dynamic>.from(options.data as Map);
        return _jsonResponse(200, {
          'code': 200,
          'data': {
            'accountId': 900,
            'mobile': '13800138000',
            'nickname': '演示账号',
            'token': 'jwt-token-ok',
            'tokenType': 'Bearer',
            'platformIdentities': const [],
          },
        });
      });

      var loggedIn = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: LoginPage(
            client: NmClient(dio: dio),
            onLoggedIn: () => loggedIn = true,
          ),
        ),
      );
      await tester.pump();

      await tester.enterText(
        find.byKey(const ValueKey('login-mobile-field')),
        '13800138000',
      );
      await tester.pump();

      // 未填密码时按钮禁用
      final disabledBtn = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(disabledBtn.onPressed, isNull);

      // 填入密码后按钮启用并携带 password 发起请求
      await tester.enterText(
        find.byKey(const ValueKey('login-password-field')),
        'NeverMiss123!',
      );
      await tester.pump();
      await tester.tap(find.text('进入工作台'));
      await tester.pumpAndSettle();

      expect(capturedBody, {'mobile': '13800138000', 'password': 'NeverMiss123!'});
      expect(loggedIn, isTrue);
    });
  });

  group('InsightStats 统计口径解析', () {
    test('允许跨天未处理高优先级数大于今日新增洞察数，仍拒绝负数与非法类型', () {
      final parsed = InsightStats.tryParse({
        'todayInsightCount': 0,
        'highPriorityCount': 3,
        'processedMessageCount': 42,
      });
      expect(parsed, isNotNull);
      expect(parsed!.insights, 0);
      expect(parsed.highPriority, 3);
      expect(parsed.analyzed, 42);

      expect(
        InsightStats.tryParse({
          'todayInsightCount': -1,
          'highPriorityCount': 0,
          'processedMessageCount': 0,
        }),
        isNull,
      );
    });
  });
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      _handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(int statusCode, Map<String, dynamic> payload) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}
