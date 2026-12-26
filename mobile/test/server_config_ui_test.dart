import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/auth_store.dart';
import 'package:nevermiss_mobile/core/download_preferences_store.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/core/nm_exception.dart';
import 'package:nevermiss_mobile/core/page_cache.dart';
import 'package:nevermiss_mobile/core/preferences_store.dart';
import 'package:nevermiss_mobile/core/server_config_store.dart';
import 'package:nevermiss_mobile/core/server_switch_coordinator.dart';
import 'package:nevermiss_mobile/features/login/login_page.dart';
import 'package:nevermiss_mobile/features/settings/settings_page.dart';
import 'package:nevermiss_mobile/main.dart';
import 'package:nevermiss_mobile/ui/nm_server_dialog.dart';
import 'package:nevermiss_mobile/ui/nm_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// T2 验收守门单测：
/// 1. PreferencesStore / DownloadPreferencesStore 跨服 originHash + accountId 命名空间隔离
///    与默认服旧键一次性回退迁移（存量升级零丢失、不掉登录）；
/// 2. ServerSwitchCoordinator 严格防崩溃窗口顺序、在途请求取消、持久化失败回滚、
///    同 origin 不登出与恢复默认切服；
/// 3. NmServerDialog 校验、非本机 http 提示、checkHealth 无 Authorization/不自动保存/仅说已连通、
///    测试失败带警告保存、已登录切服二次确认；
/// 4. LoginPage / SettingsPage 入口联动与 NeverMissApp 冷启动重启保留。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ServerConfigStore.clearMemory();
    PreferencesStore.clearMemory();
    DownloadPreferencesStore.clearMemory();
    await AuthStore.instance.clearLoginUser();
    await PageCache.clearAll();
  });

  group('originHash 命名空间与存量升级零丢失', () {
    test('originHash 确定性、规范化等价地址同哈希、不同服务器不同哈希', () {
      expect(
        ServerConfigStore.originHash('HTTPS://API.Example.COM:443/'),
        ServerConfigStore.originHash('https://api.example.com'),
      );
      expect(
        ServerConfigStore.originHash('http://192.168.1.10:8080'),
        isNot(ServerConfigStore.originHash('https://prod.example.com')),
      );
      expect(
        ServerConfigStore.originHash('http://127.0.0.1:8080'),
        'd30a576c03187167',
      );
    });

    test('存量升级在默认服一次性回退读取 v1 旧键，零丢失且不掉登录，且其他服不误继承', () async {
      SharedPreferences.setMockInitialValues({
        'accountId': '900',
        'mobile': '13800138000',
        'nickname': '老用户',
        'token': 'legacy-jwt',
        'tokenType': 'Bearer',
        'userInfo': jsonEncode({
          'accountId': '900',
          'mobile': '13800138000',
          'nickname': '老用户',
          'token': 'legacy-jwt',
          'platformIdentities': const [],
        }),
        '${PreferencesStore.keyPrefix}900': jsonEncode({
          'expandThinkingWhileStreaming': false,
          'expandInsightReasoningByDefault': true,
        }),
        '${DownloadPreferencesStore.keyPrefix}900':
            jsonEncode({'dir': '/legacy/nevermiss'}),
      });
      AuthStore.instance.clearMemoryForTest();

      await ServerConfigStore.warmUp();
      expect(await AuthStore.instance.hasLoginUser(), isTrue, reason: '存量升级不能掉登录');

      // 1) 未读默认服前切到新服：新服绝不能继承默认服的 v1 旧键
      await ServerConfigStore.save('https://server-b.example.com');
      final bPrefs = await PreferencesStore.read('900');
      final bDir = await DownloadPreferencesStore.read('900');
      expect(bPrefs, PreferencesStore.defaults);
      expect(bDir, isNull);

      // 2) 切回默认服：一次性回退读取并迁移到 v2，随后清理旧键
      await ServerConfigStore.reset();
      PreferencesStore.clearMemory();
      DownloadPreferencesStore.clearMemory();
      final aPrefs = await PreferencesStore.read('900');
      final aDir = await DownloadPreferencesStore.read('900');
      expect(aPrefs['expandThinkingWhileStreaming'], isFalse);
      expect(aPrefs['expandInsightReasoningByDefault'], isTrue);
      expect(aDir, '/legacy/nevermiss');

      final sp = await SharedPreferences.getInstance();
      expect(sp.getString('${PreferencesStore.keyPrefix}900'), isNull);
      expect(sp.getString('${DownloadPreferencesStore.keyPrefix}900'), isNull);
      expect(sp.getString(PreferencesStore.scopedKey('900')), isNotNull);
      expect(sp.getString(DownloadPreferencesStore.scopedKey('900')), isNotNull);
    });

    test('两台自托管服务器相同 accountId 的偏好与下载目录完全隔离', () async {
      await ServerConfigStore.save('http://192.168.1.10:8080');
      await PreferencesStore.write('900', {'expandThinkingWhileStreaming': false});
      await DownloadPreferencesStore.write('900', '/lan/downloads');

      await ServerConfigStore.save('https://prod.example.com');
      PreferencesStore.clearMemory();
      DownloadPreferencesStore.clearMemory();
      expect(
        (await PreferencesStore.read('900'))['expandThinkingWhileStreaming'],
        isTrue,
      );
      expect(await DownloadPreferencesStore.read('900'), isNull);

      await PreferencesStore.write('900', {'expandInsightReasoningByDefault': true});
      await DownloadPreferencesStore.write('900', '/prod/downloads');

      // 切回局域网服仍保留各自值
      await ServerConfigStore.save('http://192.168.1.10:8080');
      PreferencesStore.clearMemory();
      DownloadPreferencesStore.clearMemory();
      final lanPrefs = await PreferencesStore.read('900');
      expect(lanPrefs['expandThinkingWhileStreaming'], isFalse);
      expect(lanPrefs['expandInsightReasoningByDefault'], isFalse);
      expect(await DownloadPreferencesStore.read('900'), '/lan/downloads');
    });
  });

  group('ServerSwitchCoordinator 切服顺序、清态隔离与失败回滚', () {
    Future<void> seedLoggedInSession() async {
      await AuthStore.instance.saveLoginUser({
        'accountId': '900',
        'mobile': '13800138000',
        'nickname': '测试员',
        'token': 'old-server-jwt',
        'tokenType': 'Bearer',
        'platformIdentities': const [],
      });
      await PageCache.write(CacheKeys.homeSummary, {'count': 7});
      await PreferencesStore.write('900', {'expandThinkingWhileStreaming': false});
      await DownloadPreferencesStore.write('900', '/old/dir');
    }

    test('严格按防崩溃窗口顺序切服：取消在途→清旧态→持久化→setBaseUrl→回登录页', () async {
      await ServerConfigStore.save('https://old.example.com');
      await seedLoggedInSession();

      final inFlightStarted = Completer<void>();
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _CancellableAdapter((options, cancelFuture) async {
        if (!inFlightStarted.isCompleted) inFlightStarted.complete();
        await cancelFuture;
        throw DioException.requestCancelled(
          requestOptions: options,
          reason: 'cancelled',
        );
      });
      final client = NmClient(dio: dio);

      Object? pendingError;
      final pendingDone = client
          .request<dynamic>('/insight/stats')
          .then<void>((_) {}, onError: (Object e) => pendingError = e);
      await inFlightStarted.future;

      final steps = <String>[];
      var navigatedLogin = false;
      final outcome = await ServerSwitchCoordinator.apply(
        client: client,
        rawUrl: 'https://new.example.com:8443/',
        isLoggedIn: true,
        onStep: steps.add,
        onSwitchedToLogin: () async {
          navigatedLogin = true;
        },
      );

      expect(steps, [
        'validate',
        'cancel_inflight',
        'clear_auth_and_caches',
        'persist_origin',
        'set_base_url',
        'navigate_login',
      ]);
      expect(outcome.changed, isTrue);
      expect(outcome.loggedOut, isTrue);
      expect(outcome.activeOrigin, 'https://new.example.com:8443');
      expect(client.baseUrl, 'https://new.example.com:8443');
      expect(ServerConfigStore.currentBaseUrl, 'https://new.example.com:8443');
      expect(navigatedLogin, isTrue);

      await pendingDone;
      expect(pendingError, isA<NmException>());
      expect(await AuthStore.instance.hasLoginUser(), isFalse);
      expect(await AuthStore.instance.token(), isEmpty);
      expect(PageCache.read<Map<String, dynamic>>(CacheKeys.homeSummary), isNull);
      expect(PreferencesStore.peek('900'), isNull);
      expect(DownloadPreferencesStore.peek('900'), isNull);
    });

    test('持久化失败时完整回滚原服务器、baseUrl 与原登录态，不退出到登录页', () async {
      await ServerConfigStore.save('https://old.example.com');
      await seedLoggedInSession();

      final client = NmClient();
      var navigatedLogin = false;

      await expectLater(
        ServerSwitchCoordinator.apply(
          client: client,
          rawUrl: 'https://new.example.com',
          isLoggedIn: true,
          onSwitchedToLogin: () async => navigatedLogin = true,
          persist: ({required resetToDefault, required normalizedOrigin}) async {
            throw const ServerUrlException('磁盘写入失败');
          },
        ),
        throwsA(isA<ServerUrlException>()),
      );

      expect(navigatedLogin, isFalse);
      expect(ServerConfigStore.currentBaseUrl, 'https://old.example.com');
      expect(client.baseUrl, 'https://old.example.com');
      expect(await AuthStore.instance.hasLoginUser(), isTrue);
      expect(await AuthStore.instance.token(), 'old-server-jwt');
    });

    test('同 origin 规范化等价保存不退出登录、不清缓存', () async {
      await ServerConfigStore.save('https://api.example.com');
      await seedLoggedInSession();

      final client = NmClient();
      var navigatedLogin = false;
      final outcome = await ServerSwitchCoordinator.apply(
        client: client,
        rawUrl: '  HTTPS://API.Example.COM.:443/  ',
        isLoggedIn: true,
        onSwitchedToLogin: () async => navigatedLogin = true,
      );

      expect(outcome.changed, isFalse);
      expect(outcome.loggedOut, isFalse);
      expect(navigatedLogin, isFalse);
      expect(await AuthStore.instance.hasLoginUser(), isTrue);
      expect(await AuthStore.instance.token(), 'old-server-jwt');
      expect(
        PageCache.read<Map<String, dynamic>>(CacheKeys.homeSummary),
        isNotNull,
      );
    });

    test('恢复默认：origin 变化按切服清态退出，origin 未变化不退出', () async {
      // 场景 1：当前为自定义不同地址 → 恢复默认触发切服退出
      await ServerConfigStore.save('https://custom.example.com');
      await seedLoggedInSession();
      final client = NmClient();
      var logoutCount = 0;

      final res1 = await ServerSwitchCoordinator.apply(
        client: client,
        resetToDefault: true,
        isLoggedIn: true,
        onSwitchedToLogin: () async => logoutCount++,
      );
      expect(res1.changed, isTrue);
      expect(res1.loggedOut, isTrue);
      expect(logoutCount, 1);
      expect(ServerConfigStore.isCustom, isFalse);
      expect(ServerConfigStore.currentBaseUrl, ServerConfigStore.defaultBaseUrl);
      expect(await AuthStore.instance.hasLoginUser(), isFalse);

      // 场景 2：当前自定义的恰好等于默认地址 → 恢复默认仅清自定义标记、不退出
      await ServerConfigStore.save(ServerConfigStore.defaultBaseUrl);
      await seedLoggedInSession();
      final res2 = await ServerSwitchCoordinator.apply(
        client: client,
        resetToDefault: true,
        isLoggedIn: true,
        onSwitchedToLogin: () async => logoutCount++,
      );
      expect(res2.changed, isFalse);
      expect(res2.loggedOut, isFalse);
      expect(logoutCount, 1);
      expect(ServerConfigStore.isCustom, isFalse);
      expect(await AuthStore.instance.hasLoginUser(), isTrue);
    });
  });

  group('NmServerDialog 交互契约（测试连接 / 警告保存 / 切服确认）', () {
    testWidgets('非本机 http 明示安全提示；测试连接不带 Authorization、只说已连通且不自动保存',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await AuthStore.instance.saveLoginUser({
        'accountId': '900',
        'mobile': '13800138000',
        'token': 'secret-jwt-must-not-leak',
        'platformIdentities': const [],
      });

      RequestOptions? capturedProbe;
      final probeDio = Dio()
        ..httpClientAdapter = _FakeAdapter((options) async {
          capturedProbe = options;
          return _jsonResponse(200, {'status': 'UP'});
        });
      final client = NmClient();

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () => NmServerDialog.show(
                  ctx,
                  client: client,
                  isLoggedIn: false,
                  probeDio: probeDio,
                ),
                child: const Text('打开弹窗'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开弹窗'));
      await tester.pumpAndSettle();

      // 输入非本机局域网 http 地址
      await tester.enterText(
        find.byKey(const ValueKey('server-dialog-url-input')),
        'http://192.168.1.25:8080',
      );
      await tester.pump();
      expect(find.textContaining('非本机明文 http://'), findsOneWidget);

      // 点测试连接：不带 Authorization，文案只说已连通，且不自动保存
      await tester.tap(find.byKey(const ValueKey('server-dialog-test-btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(capturedProbe, isNotNull);
      final headersLower =
          capturedProbe!.headers.keys.map((k) => k.toLowerCase()).toSet();
      expect(headersLower.contains('authorization'), isFalse);
      expect(headersLower.contains('cookie'), isFalse);
      expect(find.textContaining('已连通'), findsOneWidget);
      expect(find.textContaining('服务器正确'), findsNothing);
      expect(ServerConfigStore.currentBaseUrl, ServerConfigStore.defaultBaseUrl,
          reason: '测试成功绝不能自动保存');
    });

    testWidgets('测试连接失败时允许带警告二次确认后保存', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final probeDio = Dio()
        ..httpClientAdapter = _FakeAdapter(
          (_) async => _jsonResponse(503, {'status': 'DOWN'}),
        );
      final client = NmClient();

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () => NmServerDialog.show(
                  ctx,
                  client: client,
                  isLoggedIn: false,
                  probeDio: probeDio,
                ),
                child: const Text('打开弹窗'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开弹窗'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('server-dialog-url-input')),
        'https://staging.example.com',
      );
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('server-dialog-test-btn')));
      await tester.pumpAndSettle();
      expect(find.textContaining('仍可带警告保存'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('server-dialog-save-btn')));
      await tester.pumpAndSettle();
      expect(find.text('连接测试未通过'), findsOneWidget);

      await tester.tap(find.text('仍要保存'));
      await tester.pumpAndSettle();

      expect(ServerConfigStore.currentBaseUrl, 'https://staging.example.com');
      expect(client.baseUrl, 'https://staging.example.com');
    });

    testWidgets('已登录同地址保存不弹出登出确认也不退出；持久化失败弹窗内回滚报错且保活登录态',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await ServerConfigStore.save('https://api.example.com');
      await AuthStore.instance.saveLoginUser({
        'accountId': '900',
        'mobile': '13800138000',
        'token': 'stay-logged-in-jwt',
        'platformIdentities': const [],
      });
      final client = NmClient();
      var loggedOut = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => NmServerDialog.show(
                      ctx,
                      client: client,
                      isLoggedIn: true,
                      onSwitchedToLogin: () async => loggedOut = true,
                    ),
                    child: const Text('打开同服'),
                  ),
                  TextButton(
                    onPressed: () => NmServerDialog.show(
                      ctx,
                      client: client,
                      isLoggedIn: true,
                      onSwitchedToLogin: () async => loggedOut = true,
                      persist: ({
                        required resetToDefault,
                        required normalizedOrigin,
                      }) async {
                        throw const ServerUrlException('模拟磁盘失败');
                      },
                    ),
                    child: const Text('打开失败回滚'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // 1) 同 origin 等价形式保存：不弹退出确认、不登出
      await tester.tap(find.text('打开同服'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('server-dialog-url-input')),
        'HTTPS://API.Example.com:443/',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('server-dialog-save-btn')));
      await tester.pumpAndSettle();
      expect(find.text('确认切换服务器？'), findsNothing);
      expect(loggedOut, isFalse);
      expect(await AuthStore.instance.token(), 'stay-logged-in-jwt');

      // 2) 切到新服但持久化失败：弹窗不关闭并展示错误，原服与登录态完整回滚
      await tester.tap(find.text('打开失败回滚'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('server-dialog-url-input')),
        'https://next.example.com',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('server-dialog-save-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('切换并退出'));
      await tester.pumpAndSettle();

      expect(find.text('模拟磁盘失败'), findsOneWidget);
      expect(loggedOut, isFalse);
      expect(ServerConfigStore.currentBaseUrl, 'https://api.example.com');
      expect(client.baseUrl, 'https://api.example.com');
      expect(await AuthStore.instance.token(), 'stay-logged-in-jwt');
    });
  });

  group('登录页 / 设置页入口与冷启动重启保留', () {
    testWidgets('登录页展示完整 origin 与来源/明文提示，修改后更新并在冷启动保留', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final client = NmClient();
      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: LoginPage(client: client, onLoggedIn: () {}),
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('login-server-entry')), findsOneWidget);
      expect(find.text(ServerConfigStore.defaultBaseUrl), findsOneWidget);
      expect(find.text('默认'), findsOneWidget);
      expect(find.text('明文 http'), findsOneWidget);

      // 点击入口修改为 HTTPS 自定义地址
      await tester.tap(find.byKey(const ValueKey('login-server-entry')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('server-dialog-url-input')),
        'https://nm.example.com:8443/',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('server-dialog-save-btn')));
      await tester.pumpAndSettle();

      expect(find.text('https://nm.example.com:8443'), findsOneWidget);
      expect(find.text('自定义'), findsOneWidget);
      expect(find.text('明文 http'), findsNothing);

      // 模拟冷启动重启：清空内存，重新挂载 NeverMissApp
      ServerConfigStore.clearMemory();
      await tester.pumpWidget(const NeverMissApp());
      await tester.pumpAndSettle();

      expect(ServerConfigStore.currentBaseUrl, 'https://nm.example.com:8443');
      expect(find.text('https://nm.example.com:8443'), findsOneWidget);
      expect(find.text('自定义'), findsOneWidget);
    });

    testWidgets('设置页服务器地址行：已登录切服明示退出账号，确认后清态并回登录页', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await AuthStore.instance.saveLoginUser({
        'accountId': '900',
        'mobile': '13800138000',
        'nickname': '测试员',
        'token': 'active-jwt',
        'platformIdentities': const [],
      });

      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = _FakeAdapter(
          (_) async => _jsonResponse(
            200,
            {'code': 200, 'data': {'sourceCount': 2, 'monitoringEnabledCount': 1}},
          ),
        );
      final client = NmClient(dio: dio);
      var loggedOut = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: NmTheme.light(),
          home: SettingsPage(
            client: client,
            onLoggedOut: () => loggedOut = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('settings-server-entry')), findsOneWidget);
      expect(find.text(ServerConfigStore.defaultBaseUrl), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('settings-server-entry')));
      await tester.pumpAndSettle();

      expect(find.textContaining('退出当前账号'), findsWidgets);

      await tester.enterText(
        find.byKey(const ValueKey('server-dialog-url-input')),
        'https://prod.example.com',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('server-dialog-save-btn')));
      await tester.pumpAndSettle();

      expect(find.text('确认切换服务器？'), findsOneWidget);
      await tester.tap(find.text('切换并退出'));
      await tester.pumpAndSettle();

      expect(loggedOut, isTrue);
      expect(await AuthStore.instance.hasLoginUser(), isFalse);
      expect(ServerConfigStore.currentBaseUrl, 'https://prod.example.com');
      expect(client.baseUrl, 'https://prod.example.com');
    });
  });
}

class _CancellableAdapter implements HttpClientAdapter {
  _CancellableAdapter(this._handler);

  final Future<ResponseBody> Function(
    RequestOptions options,
    Future<void>? cancelFuture,
  ) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      _handler(options, cancelFuture);

  @override
  void close({bool force = false}) {}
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
