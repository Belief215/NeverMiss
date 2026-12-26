import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/download_policy.dart';

/// 下载规则契约。核心是：**两类文件的下载路由不可互换**。
/// 两者分表存储（sys_file vs generated_document），用生成物的 id 去问
/// /home/download/file 必然失败，静默回退只会把契约错误伪装成偶发故障。
///
/// 生成物有自己的路由 `/home/document/generated/{id}/download`，
/// 由后端按 account_id 校验归属（见 Assistant_Document_Generation_v2.md §6.1）。
void main() {
  group('群文件（GROUP）', () {
    test('无自带 URL 时走群文件路由换取', () {
      final t = DownloadPolicy.resolve(source: 'GROUP', id: '123');
      expect(t, isNotNull);
      expect(t!.needsServerExchange, isTrue);
      expect(t.groupFileId, '123');
      expect(t.directUrl, isNull);
    });

    test('有自带 URL 时优先直接用', () {
      final t = DownloadPolicy.resolve(
        source: 'GROUP',
        id: '123',
        downloadUrl: 'https://x/y',
      );
      expect(t!.directUrl, 'https://x/y');
      expect(t.needsServerExchange, isFalse);
    });

    test('可下载', () {
      expect(DownloadPolicy.canDownload(source: 'GROUP', id: '123'), isTrue);
    });
  });

  group('生成物（GENERATED）', () {
    test('自带 URL 可直接下载', () {
      final t = DownloadPolicy.resolve(
        source: 'GENERATED',
        id: '999',
        downloadUrl: 'https://gen/a.docx',
      );
      expect(t!.directUrl, 'https://gen/a.docx');
    });

    test('无自带 URL 时走生成物自己的路由，而不是群文件路由', () {
      final t = DownloadPolicy.resolve(source: 'GENERATED', id: '999');
      expect(t, isNotNull);
      expect(t!.generatedId, '999', reason: '必须走生成物路由');
      // 这是本文件最重要的一条：绝不能落到群文件路由上。
      expect(t.groupFileId, isNull,
          reason: '生成物不得当作群文件——两者分表，那样必然失败');
      expect(t.needsServerExchange, isTrue);
    });

    test('canDownload 为 true，UI 应显示下载入口', () {
      expect(
        DownloadPolicy.canDownload(source: 'GENERATED', id: '999'),
        isTrue,
      );
    });

    test('大整数 ID 也必须走生成物路由，且不被当作群文件', () {
      final t = DownloadPolicy.resolve(source: 'GENERATED', id: '2101677517522460674');
      expect(t!.generatedId, '2101677517522460674');
      expect(t.groupFileId, isNull);
    });
  });

  group('边界', () {
    test('未知 source 且无 URL → 不可下载', () {
      expect(DownloadPolicy.resolve(source: null, id: '1'), isNull);
      expect(DownloadPolicy.resolve(source: '', id: '1'), isNull);
    });

    test('空 URL 不被当作有效地址（回落到自有路由）', () {
      final t = DownloadPolicy.resolve(source: 'GENERATED', id: '9', downloadUrl: '');
      expect(t!.directUrl, isNull, reason: '空串不是有效地址');
      expect(t.generatedId, '9', reason: '应回落到生成物路由');
    });

    test('GENERATED 空 id 不可下载', () {
      expect(DownloadPolicy.resolve(source: 'GENERATED', id: ''), isNull);
    });

    test('GROUP 空 id 不可下载', () {
      expect(DownloadPolicy.resolve(source: 'GROUP', id: ''), isNull);
    });

    test('非文件引用（task / insight / message）即使带 source=GROUP 也绝不可下载', () {
      for (final kind in const ['task', 'TASK', 'insight', 'message']) {
        expect(
          DownloadPolicy.canDownload(type: kind, source: 'GROUP', id: '123'),
          isFalse,
          reason: '$kind 不得判定为可下载文件',
        );
        expect(
          DownloadPolicy.resolve(
            type: kind,
            source: 'GROUP',
            id: '123',
            downloadUrl: 'https://example.com/fake',
          ),
          isNull,
          reason: '$kind 绝不能解析出下载目标',
        );
      }
      expect(
        DownloadPolicy.resolve(type: 'file', source: 'GROUP', id: '123')?.groupFileId,
        '123',
      );
    });
  });
}
