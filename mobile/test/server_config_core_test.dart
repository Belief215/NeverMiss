import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/auth_store.dart';
import 'package:nevermiss_mobile/core/download_service.dart';
import 'package:nevermiss_mobile/core/nm_client.dart';
import 'package:nevermiss_mobile/core/nm_exception.dart';
import 'package:nevermiss_mobile/core/server_config_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// T1 验收守门单测：
/// 1. ServerUrlValidator 表驱动规范化与方案 A 明文护栏矩阵；
/// 2. ServerConfigStore 持久化、回退默认、warmUp 重启保留、reset 与损坏值兜底；
/// 3. NmClient.request / stream / setBaseUrl / cancelActiveRequests 全出站校验与重定向拦截；
/// 4. DownloadService.download 预签名公网明文拦截、重定向拦截与合法地址放行；
/// 5. NmClient.checkHealth 独立短超时、无 Authorization/Cookie、禁重定向、64KB 响应上限、仅认 200+UP；
/// 6. Android network_security_config + Manifest 与 iOS Info.plist ATS 静态配置核验。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ServerUrlValidator 规范化与方案 A 明文护栏（表驱动）', () {
    const validCases = <({String desc, String input, String expected})>[
      (
        desc: 'HTTPS 公网域名（大小写 + 默认 443 端口 + 尾点 + 根斜杠 + 首尾空白）',
        input: '  HTTPS://API.Example.COM.:443/  ',
        expected: 'https://api.example.com',
      ),
      (
        desc: 'HTTPS 公网域名保留非默认端口',
        input: 'https://api.example.com:8443/',
        expected: 'https://api.example.com:8443',
      ),
      (
        desc: 'HTTPS 公网 IPv4 放行',
        input: 'https://8.8.8.8:8443',
        expected: 'https://8.8.8.8:8443',
      ),
      (
        desc: 'HTTPS 公网 IPv6 压缩规范化并去默认端口',
        input: 'https://[2001:0DB8:0000:0000::1]:443/',
        expected: 'https://[2001:db8::1]',
      ),
      (
        desc: 'HTTPS IDN 国际化域名转 Punycode',
        input: 'https://测试.example.com:443',
        expected: 'https://xn--0zwm56d.example.com',
      ),
      (
        desc: 'HTTP localhost 去默认 80 端口与尾点',
        input: 'http://LOCALHOST.:80/',
        expected: 'http://localhost',
      ),
      (
        desc: 'HTTP 127.0.0.1 保留非默认端口',
        input: 'http://127.0.0.1:8080/',
        expected: 'http://127.0.0.1:8080',
      ),
      (
        desc: 'HTTP IPv6 回环 ::1 规范化',
        input: 'http://[0:0:0:0:0:0:0:1]:8080/',
        expected: 'http://[::1]:8080',
      ),
      (
        desc: 'HTTP RFC1918 10.0.0.0/8 放行',
        input: 'http://10.0.0.5:8080',
        expected: 'http://10.0.0.5:8080',
      ),
      (
        desc: 'HTTP RFC1918 172.16.0.0/12 下界放行',
        input: 'http://172.16.0.1:8080',
        expected: 'http://172.16.0.1:8080',
      ),
      (
        desc: 'HTTP RFC1918 172.16.0.0/12 上界放行',
        input: 'http://172.31.255.254:80',
        expected: 'http://172.31.255.254',
      ),
      (
        desc: 'HTTP RFC1918 192.168.0.0/16 放行',
        input: 'http://192.168.1.23:8080/',
        expected: 'http://192.168.1.23:8080',
      ),
      (
        desc: 'HTTP Tailscale / CGNAT 100.64.0.0/10 下界放行',
        input: 'http://100.64.0.1:8080',
        expected: 'http://100.64.0.1:8080',
      ),
      (
        desc: 'HTTP Tailscale / CGNAT 100.64.0.0/10 上界放行',
        input: 'http://100.127.255.254:8080',
        expected: 'http://100.127.255.254:8080',
      ),
      (
        desc: 'HTTP IPv6 ULA fc00::/7（fc00 与 fd00）放行',
        input: 'http://[FD12:3456:0000::1]:80/',
        expected: 'http://[fd12:3456::1]',
      ),
    ];

    for (final c in validCases) {
      test('允许: ${c.desc}', () {
        expect(ServerUrlValidator.validateOrigin(c.input), c.expected);
      });
    }

    const rejectedCases = <({String desc, String input})>[
      (desc: '空串', input: '   '),
      (desc: '缺少协议', input: '192.168.1.10:8080'),
      (desc: '非 http/https 协议', input: 'ftp://192.168.1.10:21'),
      (desc: 'javascript 伪协议', input: 'javascript://alert(1)'),
      (desc: '包含内部空白', input: 'https://api.example.com /'),
      (desc: '包含反斜杠', input: r'https://api.example.com\evil.com'),
      (desc: '包含 userInfo 账号密码', input: 'https://user:pass@api.example.com'),
      (desc: '包含空 userInfo @', input: 'https://@api.example.com'),
      (desc: '包含 query 查询串', input: 'https://api.example.com?a=1'),
      (desc: '包含空 query ?', input: 'https://api.example.com?'),
      (desc: '包含 fragment 锚点', input: 'https://api.example.com#sec'),
      (desc: '包含非根子路径 /nevermiss', input: 'https://api.example.com/nevermiss'),
      (desc: '包含双斜杠路径 //', input: 'https://api.example.com//'),
      (desc: '端口为 0', input: 'https://api.example.com:0'),
      (desc: '端口超过 65535', input: 'https://api.example.com:65536'),
      (desc: '空端口冒号', input: 'https://api.example.com:'),
      (desc: 'IPv6 未加方括号', input: 'http://::1:8080'),
      (desc: 'IPv6 带网卡作用域 %', input: 'http://[fe80::1%eth0]:8080'),
      (desc: '公网域名走明文 http', input: 'http://api.example.com'),
      (desc: '公网 IPv4 走明文 http', input: 'http://8.8.8.8:8080'),
      (desc: '非 IP 局域网域名 *.local 走明文 http', input: 'http://mybox.local:8080'),
      (desc: '非 IP 局域网域名 nas.lan 走明文 http', input: 'http://nas.lan:8080'),
      (desc: '非 IP 容器主机名 minio 走明文 http', input: 'http://minio:9000'),
      (desc: '0.0.0.0 走明文 http', input: 'http://0.0.0.0:8080'),
      (desc: '172.15.255.255（RFC1918 下界外）走明文 http', input: 'http://172.15.255.255:8080'),
      (desc: '172.32.0.1（RFC1918 上界外）走明文 http', input: 'http://172.32.0.1:8080'),
      (desc: '100.63.255.255（Tailscale 下界外）走明文 http', input: 'http://100.63.255.255:8080'),
      (desc: '100.128.0.1（Tailscale 上界外）走明文 http', input: 'http://100.128.0.1:8080'),
      (desc: '链路本地 169.254.1.1 走明文 http', input: 'http://169.254.1.1:8080'),
      (desc: '组播 224.0.0.1 走明文 http', input: 'http://224.0.0.1:8080'),
      (desc: '保留段 240.0.0.1 走明文 http', input: 'http://240.0.0.1:8080'),
      (desc: 'IPv6 公网走明文 http', input: 'http://[2001:db8::1]:8080'),
      (desc: 'IPv6 链路本地 fe80::1 走明文 http', input: 'http://[fe80::1]:8080'),
      (desc: 'IPv6 组播 ff02::1 走明文 http', input: 'http://[ff02::1]:8080'),
      (desc: 'IPv6 未指定 :: 走明文 http', input: 'http://[::]:8080'),
      (desc: 'IPv4 映射 IPv6 公网走明文 http', input: 'http://[::ffff:8.8.8.8]:8080'),
      (desc: 'IPv4 映射 IPv6 回环走明文 http', input: 'http://[::ffff:127.0.0.1]:8080'),
      (desc: 'IPv4 映射 IPv6 私网走明文 http', input: 'http://[::ffff:192.168.1.1]:8080'),
      (desc: '非 127.0.0.1 的 127.0.0.2 走明文 http', input: 'http://127.0.0.2:8080'),
      (desc: 'IPv4 带尾点非法', input: 'http://192.168.1.1.:8080'),
      (desc: '八进制前导零 IP 绕过', input: 'http://0177.0.0.1:8080'),
      (desc: '短格式/整数 IP 绕过', input: 'http://127.1:8080'),
      (desc: '十进制整数 IP 绕过', input: 'http://2130706433:8080'),
      (desc: '连续双点非法主机名', input: 'https://api..example.com'),
      (desc: 'xn-- 前缀混用非 ASCII 非法', input: 'https://xn--测试.example.com'),
    ];

    for (final c in rejectedCases) {
      test('拒绝: ${c.desc}', () {
        expect(
          () => ServerUrlValidator.validateOrigin(c.input),
          throwsA(isA<ServerUrlException>()),
        );
      });
    }

    test('isSameOrigin 按规范化 origin 比对同一服务器', () {
      expect(
        ServerUrlValidator.isSameOrigin(
          'HTTPS://API.Example.COM.:443/',
          'https://api.example.com',
        ),
        isTrue,
      );
      expect(
        ServerUrlValidator.isSameOrigin(
          'http://[0:0:0:0:0:0:0:1]:80/',
          'http://[::1]',
        ),
        isTrue,
      );
      expect(
        ServerUrlValidator.isSameOrigin(
          'https://api.example.com:8443',
          'https://api.example.com',
        ),
        isFalse,
      );
    });
  });

  group('ServerConfigStore 持久化与重启保留', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      ServerConfigStore.clearMemory();
    });

    test('未配置时回退编译期默认地址，save 后规范化存储且重启 warmUp 保留', () async {
      await ServerConfigStore.warmUp();
      expect(ServerConfigStore.isCustom, isFalse);
      expect(ServerConfigStore.currentBaseUrl, ServerConfigStore.defaultBaseUrl);

      final saved = await ServerConfigStore.save('  HTTPS://API.Example.COM:443/  ');
      expect(saved, 'https://api.example.com');
      expect(ServerConfigStore.isCustom, isTrue);
      expect(ServerConfigStore.currentBaseUrl, 'https://api.example.com');

      // 模拟冷重启：清内存后重新 warmUp
      ServerConfigStore.clearMemory();
      expect(ServerConfigStore.isCustom, isFalse);
      final restored = await ServerConfigStore.warmUp();
      expect(restored, 'https://api.example.com');
      expect(ServerConfigStore.isCustom, isTrue);

      // reset 后恢复默认
      final afterReset = await ServerConfigStore.reset();
      expect(afterReset, ServerConfigStore.defaultBaseUrl);
      expect(ServerConfigStore.isCustom, isFalse);
    });

    test('save 非法地址抛出异常且不破坏原有配置', () async {
      await ServerConfigStore.save('https://api.example.com');
      await expectLater(
        ServerConfigStore.save('http://8.8.8.8:8080'),
        throwsA(isA<ServerUrlException>()),
      );
      expect(ServerConfigStore.currentBaseUrl, 'https://api.example.com');
    });

    test('磁盘存在非法/被篡改的明文公网地址时 warmUp 自动清理并回退默认', () async {
      SharedPreferences.setMockInitialValues({
        ServerConfigStore.storageKey: 'http://evil.example.com',
      });
      ServerConfigStore.clearMemory();

      final active = await ServerConfigStore.warmUp();
      expect(active, ServerConfigStore.defaultBaseUrl);
      expect(ServerConfigStore.isCustom, isFalse);
    });
  });

  group('NmClient 全出站校验、setBaseUrl 与重定向拦截', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      ServerConfigStore.clearMemory();
    });

    test('setBaseUrl 同步更新 request 与 stream 目标地址且均强制 followRedirects=false',
        () async {
      final seenRequests = <RequestOptions>[];
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _FakeAdapter((options) async {
        seenRequests.add(options);
        if (options.path.contains('/stream')) {
          return ResponseBody.fromString(
            'data: {"type":"done"}\n\n',
            200,
            headers: {
              Headers.contentTypeHeader: ['text/event-stream'],
            },
          );
        }
        return _jsonResponse(200, {'code': 200, 'data': {'ok': true}});
      });

      final client = NmClient(dio: dio);
      expect(client.setBaseUrl('https://API.Example.com:443/'),
          'https://api.example.com');
      expect(client.baseUrl, 'https://api.example.com');

      await client.request<Map<String, dynamic>>('/insight/stats');
      await client.stream('/api/assistant/chat/stream', data: {'q': 'hi'});

      expect(seenRequests.length, 2);
      expect(seenRequests[0].uri.toString(),
          'https://api.example.com/insight/stats');
      expect(seenRequests[0].followRedirects, isFalse);
      expect(seenRequests[1].uri.toString(),
          'https://api.example.com/api/assistant/chat/stream');
      expect(seenRequests[1].followRedirects, isFalse);
    });

    test('baseUrl 被篡改为公网明文 http 时，request 与 stream 均在出站前被拦截（0 次网络发包）',
        () async {
      var networkHits = 0;
      final dio = Dio(BaseOptions(
        baseUrl: 'http://evil.example.com',
        validateStatus: (_) => true,
      ));
      dio.httpClientAdapter = _FakeAdapter((_) async {
        networkHits++;
        return _jsonResponse(200, {'code': 200, 'data': const {}});
      });

      final client = NmClient(dio: dio);
      await expectLater(
        client.request<dynamic>('/insight/stats'),
        throwsA(isA<NmException>()),
      );
      await expectLater(
        client.stream('/api/assistant/chat/stream', data: const {}),
        throwsA(isA<NmException>()),
      );
      // 传入绝对公网明文 URL 或无双斜杠伪协议同样拦截
      client.setBaseUrl('https://api.example.com');
      await expectLater(
        client.request<dynamic>('http://8.8.8.8:8080/steal'),
        throwsA(isA<NmException>()),
      );
      await expectLater(
        client.request<dynamic>('http:8.8.8.8/steal'),
        throwsA(isA<NmException>()),
      );
      expect(networkHits, 0);

      // 相对路径本身携带 URL 查询值不被误拦截
      await client.request<dynamic>('/insight/items?ref=https://example.com');
      expect(networkHits, 1);
    });

    test('cancelActiveRequests 立即中断在途 request 与 stream，并在切服后恢复正常请求',
        () async {
      final started = Completer<void>();
      final streamStarted = Completer<void>();
      final dio = Dio(BaseOptions(
        baseUrl: 'https://old.example.com',
        validateStatus: (_) => true,
      ));
      dio.httpClientAdapter = _CancellableAdapter((options, cancelFuture) async {
        if (options.uri.host == 'new.example.com') {
          return _jsonResponse(200, {'code': 200, 'data': 'switched'});
        }
        if (options.path.contains('/stream')) {
          if (!streamStarted.isCompleted) streamStarted.complete();
        } else {
          if (!started.isCompleted) started.complete();
        }
        await cancelFuture;
        throw DioException.requestCancelled(
          requestOptions: options,
          reason: 'cancelled',
        );
      });

      final client = NmClient(dio: dio);
      final reqFuture = client.request<dynamic>('/insight/stats');
      final callerToken = CancelToken();
      final streamFuture = client.stream(
        '/api/assistant/chat/stream',
        data: const {'q': 'hi'},
        cancelToken: callerToken,
      );

      await Future.wait([started.future, streamStarted.future]);
      client.cancelActiveRequests('switch_server');

      await expectLater(reqFuture, throwsA(isA<NmException>()));
      await expectLater(streamFuture, throwsA(isA<NmException>()));

      // 切服后新请求使用全新的会话令牌，正常成功
      client.setBaseUrl('https://new.example.com');
      final res = await client.request<String>('/insight/stats');
      expect(res, 'switched');
    });

    test('request 与 stream 遇到 302 重定向均拒绝跟随并报错', () async {
      final dio = Dio(BaseOptions(
        baseUrl: 'https://api.example.com',
        validateStatus: (_) => true,
      ));
      dio.httpClientAdapter = _FakeAdapter((_) async {
        return ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': ['http://evil.example.com/phish'],
          },
        );
      });

      final client = NmClient(dio: dio);
      await expectLater(
        client.request<dynamic>('/insight/stats'),
        throwsA(isA<NmException>().having(
          (e) => e.message,
          'message',
          contains('重定向'),
        )),
      );
      await expectLater(
        client.stream('/api/assistant/chat/stream', data: const {}),
        throwsA(isA<NmException>().having(
          (e) => e.message,
          'message',
          contains('重定向'),
        )),
      );
    });
  });

  group('DownloadService 出站护栏（预签名公网明文不得绕过）', () {
    test('预签名公网 http:// 下载链接在发包前即被拦截', () async {
      var networkHits = 0;
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter((_) async {
        networkHits++;
        return ResponseBody.fromString('ok', 200);
      });

      final service = DownloadService(dio: dio);
      await expectLater(
        service.download(
          url: 'http://8.8.8.8:9000/nevermiss-bucket/report.pdf?X-Amz-Signature=abc',
          fileName: 'report.pdf',
        ),
        throwsA(isA<DownloadException>()),
      );
      await expectLater(
        service.download(
          url: 'http://minio.example.com/bucket/a.docx?sig=1',
          fileName: 'a.docx',
        ),
        throwsA(isA<DownloadException>()),
      );
      expect(networkHits, 0);
    });

    test('公网 https:// 与私网 http:// 下载链接校验通过且禁用重定向跟随', () async {
      // 验证合法 URL 校验层放行（不触碰 path_provider 磁盘写入，通过重定向响应检验选项与拦截）
      final tempDir = await Directory.systemTemp.createTemp('nm_dl_guard_');
      addTearDown(() => tempDir.delete(recursive: true));

      SharedPreferences.setMockInitialValues({});
      await AuthStore.instance.saveLoginUser({
        'accountId': 901,
        'mobile': '13800138000',
        'token': 'tok',
        'platformIdentities': const [],
      });

      RequestOptions? captured;
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter((options) async {
        captured = options;
        return ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': ['http://8.8.8.8/evil.bin'],
          },
        );
      });

      final service = _TestDownloadService(dio: dio, targetDir: tempDir);
      await expectLater(
        service.download(
          url: 'https://files.example.com/bucket/a.pdf?X-Amz-Signature=xyz',
          fileName: 'a.pdf',
          accountId: '901',
        ),
        throwsA(isA<DownloadException>().having(
          (e) => e.message,
          'message',
          contains('重定向'),
        )),
      );
      expect(captured, isNotNull);
      expect(captured!.followRedirects, isFalse);
    });
  });

  group('NmClient.checkHealth 独立探活约束', () {
    test('成功：200 + status==UP 返回 ok=true、不带 Authorization/Cookie 且不跟随重定向',
        () async {
      SharedPreferences.setMockInitialValues({});
      await AuthStore.instance.saveLoginUser({
        'accountId': 900,
        'mobile': '13800138000',
        'token': 'secret-old-jwt',
        'platformIdentities': const [],
      });

      RequestOptions? captured;
      final probeDio = Dio();
      probeDio.httpClientAdapter = _FakeAdapter((options) async {
        captured = options;
        return _jsonResponse(200, {'status': 'UP'});
      });

      final beforeUrl = ServerConfigStore.currentBaseUrl;
      final result = await NmClient.checkHealth(
        '  HTTPS://API.Example.com:443/ ',
        probeDio: probeDio,
      );
      expect(result.ok, isTrue);
      expect(result.normalizedOrigin, 'https://api.example.com');
      expect(result.message, '已连通');
      expect(ServerConfigStore.currentBaseUrl, beforeUrl,
          reason: 'checkHealth 绝不能自动改动当前已保存的服务器地址');
      expect(captured, isNotNull);
      expect(captured!.uri.toString(), 'https://api.example.com/actuator/health');
      expect(captured!.followRedirects, isFalse);
      final headerKeys =
          captured!.headers.keys.map((k) => k.toLowerCase()).toSet();
      expect(headerKeys.contains('authorization'), isFalse,
          reason: '探活绝不能泄露旧服 JWT');
      expect(headerKeys.contains('cookie'), isFalse);
    });

    test('非 UP 状态、非 200 状态码、302 重定向与超过 64KB 响应体均判定失败', () async {
      // 1) 200 但 status=DOWN
      var probeDio = Dio()
        ..httpClientAdapter = _FakeAdapter(
          (_) async => _jsonResponse(200, {'status': 'DOWN'}),
        );
      var res = await NmClient.checkHealth(
        'http://192.168.1.10:8080',
        probeDio: probeDio,
      );
      expect(res.ok, isFalse);

      // 2) HTTP 503
      probeDio = Dio()
        ..httpClientAdapter = _FakeAdapter(
          (_) async => _jsonResponse(503, {'status': 'DOWN'}),
        );
      res = await NmClient.checkHealth(
        'http://192.168.1.10:8080',
        probeDio: probeDio,
      );
      expect(res.ok, isFalse);
      expect(res.statusCode, 503);

      // 3) 302 重定向
      probeDio = Dio()
        ..httpClientAdapter = _FakeAdapter(
          (_) async => ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['https://other.example.com/actuator/health'],
            },
          ),
        );
      res = await NmClient.checkHealth(
        'https://api.example.com',
        probeDio: probeDio,
      );
      expect(res.ok, isFalse);
      expect(res.message, contains('重定向'));

      // 4) 响应体 > 64KB 流式截断拒绝（无 Content-Length 头）
      final hugeBytes = Uint8List(65 * 1024)..fillRange(0, 65 * 1024, 0x20);
      probeDio = Dio()
        ..httpClientAdapter = _FakeAdapter(
          (_) async => ResponseBody(
            Stream<Uint8List>.fromIterable([hugeBytes]),
            200,
          ),
        );
      res = await NmClient.checkHealth(
        'https://api.example.com',
        probeDio: probeDio,
      );
      expect(res.ok, isFalse);
      expect(res.message, contains('64 KB'));

      // 5) 流式响应体挂起超时自动终止
      final stalledController = StreamController<Uint8List>();
      addTearDown(stalledController.close);
      probeDio = Dio()
        ..httpClientAdapter = _FakeAdapter(
          (_) async => ResponseBody(stalledController.stream, 200),
        );
      res = await NmClient.checkHealth(
        'https://api.example.com',
        probeDio: probeDio,
        timeout: const Duration(milliseconds: 50),
      );
      expect(res.ok, isFalse);
      expect(res.message, contains('超时'));

      // 6) 非法公网明文地址直接被拦截，0 网络调用
      var hits = 0;
      probeDio = Dio()
        ..httpClientAdapter = _FakeAdapter((_) async {
          hits++;
          return _jsonResponse(200, {'status': 'UP'});
        });
      res = await NmClient.checkHealth(
        'http://8.8.8.8:8080',
        probeDio: probeDio,
      );
      expect(res.ok, isFalse);
      expect(hits, 0);
    });
  });

  group('平台网络配置静态守门（Android + iOS）', () {
    test('AndroidManifest 引用 network_security_config 且配置合法', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(
        manifest,
        contains('android:networkSecurityConfig="@xml/network_security_config"'),
      );
      final netSec = File(
        'android/app/src/main/res/xml/network_security_config.xml',
      ).readAsStringSync();
      expect(netSec, contains('cleartextTrafficPermitted="true"'));
    });

    test('iOS Info.plist 启用 NSAllowsLocalNetworking 且禁用 NSAllowsArbitraryLoads',
        () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, contains('<key>NSAllowsLocalNetworking</key>'));
      expect(plist, isNot(contains('<key>NSAllowsArbitraryLoads</key>')));
    });
  });
}

class _TestDownloadService extends DownloadService {
  _TestDownloadService({super.dio, required this.targetDir});

  final Directory targetDir;

  @override
  Future<Directory> resolveDirectory(String? accountId) async => targetDir;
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
