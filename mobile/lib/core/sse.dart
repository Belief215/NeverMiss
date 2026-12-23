import 'dart:async';
import 'dart:convert';

/// 助理流式事件。
sealed class AssistantEvent {
  const AssistantEvent();
}

class ThinkingDelta extends AssistantEvent {
  const ThinkingDelta(this.text);
  final String text;
}

class TextDelta extends AssistantEvent {
  const TextDelta(this.content);
  final String content;
}

class ToolCallEvent extends AssistantEvent {
  const ToolCallEvent(this.data);
  final Map<String, dynamic> data;
}

class DocumentProposalEvent extends AssistantEvent {
  const DocumentProposalEvent(this.data);
  final Map<String, dynamic> data;
}

class DoneEvent extends AssistantEvent {
  const DoneEvent(this.data);
  final Map<String, dynamic> data;
}

class ErrorEvent extends AssistantEvent {
  const ErrorEvent(this.message);
  final String message;
}

/// SSE 分帧器。对应 `frontend/src/api/assistant.js` 的 `parseSseFrames`。
///
/// **为什么必须缓冲**：网络分片不按帧边界切分，一帧可能被拆到两个 chunk，
/// 甚至拆在一个多字节字符中间。因此：
/// - 文本用 [`utf8.decoder`] 的 `stream: true` 增量解码，**不能**对每个 chunk
///   单独 `utf8.decode`——那样中文会在边界处变成乱码。
/// - 只有遇到空行（`\n\n`）才认为该帧完整，最后一段留在缓冲里等下一个 chunk。
///
/// 这两点是双语（中英）流式最容易踩的坑，这里按 H5 的既有行为逐条对齐。
class SseParser {
  final StringBuffer _buffer = StringBuffer();
  bool _sawTerminal = false;

  /// 是否已收到终止事件（done/error）。收到后调用方应停止等待。
  bool get sawTerminal => _sawTerminal;

  /// 送入一段已解码文本，返回本次可派发的事件。
  List<AssistantEvent> push(String chunk) {
    _buffer.write(chunk);
    return _drain();
  }

  /// 流结束时调用：处理没有以空行结尾的尾帧。
  List<AssistantEvent> flush() {
    final events = _drain();
    final rest = _buffer.toString();
    if (rest.trim().isNotEmpty) {
      _buffer.clear();
      events.addAll(_parseBlock(rest));
    }
    return events;
  }

  List<AssistantEvent> _drain() {
    final events = <AssistantEvent>[];
    final text = _buffer.toString().replaceAll('\r\n', '\n');
    final parts = text.split('\n\n');
    // 最后一段可能是不完整帧，保留在缓冲中。
    final rest = parts.removeLast();
    _buffer
      ..clear()
      ..write(rest);

    for (final block in parts) {
      if (block.trim().isEmpty) continue;
      events.addAll(_parseBlock(block));
      // 终止事件（done / error）之后的内容一律丢弃：同一个 chunk 里可能
      // 同时含 done 与后续帧，若全部派发，调用方会在回答已完成之后又收到
      // 增量，表现为重复渲染。
      if (_sawTerminal) break;
    }
    return events;
  }

  List<AssistantEvent> _parseBlock(String block) {
    var eventName = 'message';
    final dataLines = <String>[];
    for (final line in block.split('\n')) {
      if (line.startsWith('event:')) {
        eventName = line.substring('event:'.length).trim();
      } else if (line.startsWith('data:')) {
        dataLines.add(line.substring('data:'.length).trim());
      }
    }
    if (dataLines.isEmpty) return const [];

    Map<String, dynamic>? data;
    try {
      final decoded = jsonDecode(dataLines.join('\n'));
      if (decoded is Map<String, dynamic>) data = decoded;
    } catch (_) {
      // 单个畸形帧不应中断整条流。
      return const [];
    }
    if (data == null) return const [];

    switch (eventName) {
      case 'thinking_delta':
        return [ThinkingDelta('${data['text'] ?? ''}')];
      case 'text_delta':
        return [TextDelta('${data['content'] ?? ''}')];
      case 'tool_call':
        return [ToolCallEvent(data)];
      case 'document_proposal':
        return [DocumentProposalEvent(data)];
      case 'done':
        _sawTerminal = true;
        return [DoneEvent(data)];
      case 'error':
        _sawTerminal = true;
        return [ErrorEvent('${data['message'] ?? '助理暂时无法回答'}')];
      default:
        return const [];
    }
  }
}

/// 把字节流解码成文本流，并交给 [SseParser] 分帧。
///
/// 单独抽出来是因为这一层最容易写错，也最值得单测：它同时处理
/// **多字节字符跨 chunk** 与**帧跨 chunk** 两件事。
///
/// 注意 `cast<List<int>>()`：Dio 给出的是 `Stream<Uint8List>`。虽然
/// `Uint8List` 是 `List<int>` 的子类型，但 `Stream` 的协变会让运行时的
/// `transform` 以 `StreamTransformer<Uint8List, String>` 去做类型检查，
/// 而 `utf8.decoder` 声明的是 `StreamTransformer<List<int>, String>`，
/// 于是抛 `_TypeError`。单测里 `Stream.fromIterable` 会被上下文推成
/// `Stream<List<int>>` 从而掩盖这个问题——这正是必须在真机上跑一次的原因。
Stream<AssistantEvent> decodeSseStream(Stream<List<int>> byteStream) async* {
  final parser = SseParser();
  // stream: true —— 允许在 chunk 边界留下半个多字节字符，等后续字节补齐。
  await for (final chunk in byteStream.cast<List<int>>().transform(utf8.decoder)) {
    for (final event in parser.push(chunk)) {
      yield event;
    }
    if (parser.sawTerminal) return;
  }
  for (final event in parser.flush()) {
    yield event;
  }
}
