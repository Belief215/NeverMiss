import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nevermiss_mobile/core/sse.dart';

/// SSE 分帧与解码的边界契约。
///
/// 这些断言对应 `frontend/src/api/assistant.js` 的既有行为。两个最容易
/// 出错的地方被单独覆盖：
/// 1. 一帧被拆到两个 chunk（网络分片不按帧边界切分）
/// 2. 一个多字节字符被拆到两个 chunk（中文流式必然遇到）
void main() {
  group('帧解析', () {
    test('单个完整帧', () {
      final p = SseParser();
      final events = p.push('event: text_delta\ndata: {"content":"你好"}\n\n');
      expect(events, hasLength(1));
      expect((events.first as TextDelta).content, '你好');
    });

    test('一帧被拆成两个 chunk，必须缓冲到空行才派发', () {
      final p = SseParser();
      final first = p.push('event: text_delta\ndata: {"cont');
      expect(first, isEmpty, reason: '未遇空行不得派发半截帧');
      final second = p.push('ent":"完整"}\n\n');
      expect(second, hasLength(1));
      expect((second.first as TextDelta).content, '完整');
    });

    test('一个 chunk 含多帧', () {
      final p = SseParser();
      final events = p.push(
        'event: text_delta\ndata: {"content":"A"}\n\n'
        'event: text_delta\ndata: {"content":"B"}\n\n',
      );
      expect(events.map((e) => (e as TextDelta).content), ['A', 'B']);
    });

    test('CRLF 换行等价于 LF', () {
      final p = SseParser();
      final events = p.push('event: text_delta\r\ndata: {"content":"X"}\r\n\r\n');
      expect(events, hasLength(1));
      expect((events.first as TextDelta).content, 'X');
    });

    test('尾帧没有空行结尾时，flush 必须补上', () {
      final p = SseParser();
      expect(p.push('event: text_delta\ndata: {"content":"尾巴"}'), isEmpty);
      final events = p.flush();
      expect(events, hasLength(1));
      expect((events.first as TextDelta).content, '尾巴');
    });

    test('畸形 JSON 帧不中断整条流', () {
      final p = SseParser();
      final events = p.push(
        'event: text_delta\ndata: {不是合法JSON}\n\n'
        'event: text_delta\ndata: {"content":"后续正常"}\n\n',
      );
      expect(events, hasLength(1), reason: '坏帧应被跳过而不是抛异常');
      expect((events.first as TextDelta).content, '后续正常');
    });

    test('无 data 行的帧被忽略', () {
      final p = SseParser();
      expect(p.push('event: ping\n\n'), isEmpty);
    });
  });

  group('事件类型分派', () {
    test('六类事件各自映射', () {
      final p = SseParser();
      final events = p.push(
        'event: thinking_delta\ndata: {"text":"思考"}\n\n'
        'event: text_delta\ndata: {"content":"正文"}\n\n'
        'event: tool_call\ndata: {"tool":"query_files"}\n\n'
        'event: document_proposal\ndata: {"kind":"generate"}\n\n'
        'event: done\ndata: {"ok":true}\n\n',
      );
      expect(events[0], isA<ThinkingDelta>());
      expect((events[0] as ThinkingDelta).text, '思考');
      expect(events[1], isA<TextDelta>());
      expect(events[2], isA<ToolCallEvent>());
      expect((events[2] as ToolCallEvent).data['tool'], 'query_files');
      expect(events[3], isA<DocumentProposalEvent>());
      expect(events[4], isA<DoneEvent>());
    });

    test('done / error 是终止事件', () {
      final p = SseParser();
      expect(p.sawTerminal, isFalse);
      p.push('event: done\ndata: {}\n\n');
      expect(p.sawTerminal, isTrue);
    });

    test('error 事件带出后端文案', () {
      final p = SseParser();
      final events = p.push('event: error\ndata: {"message":"模型不可用"}\n\n');
      expect((events.first as ErrorEvent).message, '模型不可用');
      expect(p.sawTerminal, isTrue);
    });
  });

  group('字节流解码（多字节字符跨 chunk）', () {
    test('中文被拆到两个字节 chunk 时不产生乱码', () async {
      // "你好" 的 UTF-8 是 6 字节；在中间切开，模拟网络分片。
      final payload = 'event: text_delta\ndata: {"content":"你好"}\n\n';
      final bytes = utf8.encode(payload);
      // 切在一个汉字的 3 字节中间
      final cut = payload.indexOf('你') + 1;
      final chunks = [bytes.sublist(0, cut), bytes.sublist(cut)];

      final events = await decodeSseStream(Stream.fromIterable(chunks)).toList();
      expect(events, hasLength(1));
      expect(
        (events.first as TextDelta).content,
        '你好',
        reason: '必须增量解码，否则 chunk 边界处中文会变成替换字符',
      );
    });

    test('逐字节投喂也不乱码', () async {
      final payload = 'event: text_delta\ndata: {"content":"群聊摘要"}\n\n';
      final bytes = utf8.encode(payload);
      final chunks = [for (final b in bytes) [b]];

      final events = await decodeSseStream(Stream.fromIterable(chunks)).toList();
      expect(events, hasLength(1));
      expect((events.first as TextDelta).content, '群聊摘要');
    });

    test('帧边界与字符边界同时被切开', () async {
      final payload =
          'event: text_delta\ndata: {"content":"第一段"}\n\n'
          'event: text_delta\ndata: {"content":"第二段"}\n\n';
      final bytes = utf8.encode(payload);
      final chunks = [
        bytes.sublist(0, 12),
        bytes.sublist(12, 30),
        bytes.sublist(30, 31),
        bytes.sublist(31),
      ];
      final events = await decodeSseStream(Stream.fromIterable(chunks)).toList();
      expect(events.map((e) => (e as TextDelta).content), ['第一段', '第二段']);
    });

    test('收到终止事件后停止消费剩余字节', () async {
      final payload =
          'event: done\ndata: {}\n\n'
          'event: text_delta\ndata: {"content":"终止后不应派发"}\n\n';
      final events =
          await decodeSseStream(Stream.fromIterable([utf8.encode(payload)])).toList();
      expect(events, hasLength(1));
      expect(events.first, isA<DoneEvent>());
    });

    test('Uint8List 流（Dio 的真实类型）可被解码', () async {
      // 回归：Dio 给的是 Stream<Uint8List>。若内部直接 transform(utf8.decoder)
      // 会因 StreamTransformer 的类型协变抛 _TypeError，而 Stream<List<int>>
      // 的单测掩盖这一点——这里显式用 Uint8List 复现真实调用。
      final payload = 'event: text_delta\ndata: {"content":"真实类型"}\n\n';
      final bytes = Uint8List.fromList(utf8.encode(payload));
      final events =
          await decodeSseStream(Stream<Uint8List>.value(bytes)).toList();
      expect(events, hasLength(1));
      expect((events.first as TextDelta).content, '真实类型');
    });

    test('流结束但无终止事件时，尾帧仍被派发（由调用方判定中断）', () async {
      final payload = 'event: text_delta\ndata: {"content":"半截"}';
      final events =
          await decodeSseStream(Stream.fromIterable([utf8.encode(payload)])).toList();
      expect(events, hasLength(1));
      expect((events.first as TextDelta).content, '半截');
    });
  });
}
