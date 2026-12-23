import 'dart:async';

import 'package:dio/dio.dart';

import '../core/nm_client.dart';
import '../core/nm_exception.dart';
import '../core/sse.dart';

/// 助理接口。对应 `frontend/src/api/assistant.js`。
///
/// 身份与数据范围由后端从 JWT 解析——**前端不传 accountId / groupIds**。
class AssistantApi {
  AssistantApi(this._client);

  final NmClient _client;

  /// 非流式对话（保留能力，当前 UI 走流式）。
  Future<Map<String, dynamic>> chat(Map<String, dynamic> payload) async {
    return _client.request<Map<String, dynamic>>(
      '/api/assistant/chat',
      method: 'POST',
      data: payload,
    );
  }

  /// 流式对话。返回事件流，由调用方消费。
  ///
  /// 使用 `POST` + 流式响应体，而非 `EventSource`——后者不支持 POST 与
  /// `Authorization` 头。
  Stream<AssistantEvent> streamChat(
    Map<String, dynamic> payload, {
    CancelToken? cancelToken,
  }) async* {
    final response = await _client.stream(
      '/api/assistant/chat/stream',
      data: payload,
      cancelToken: cancelToken,
    );
    final body = response.data;
    if (body == null) throw NmException('当前环境不支持流式响应');
    yield* decodeSseStream(body.stream);
  }

  /// `GET /api/assistant/conversations`
  /// [size] 默认 50——与 H5 的 `getAssistantConversations({ size: 50 })` 一致。
  /// 之前用 20，会话多时会出现"看不到更早的会话"。
  Future<Map<String, dynamic>> conversations({int current = 1, int size = 50}) async {
    return _client.request<Map<String, dynamic>>(
      '/api/assistant/conversations',
      params: {'current': current, 'size': size},
    );
  }

  /// `GET /api/assistant/conversations/{id}` → 消息列表
  Future<List<dynamic>> messages(String conversationId) async {
    final data = await _client.request<dynamic>(
      '/api/assistant/conversations/${Uri.encodeComponent(conversationId)}',
    );
    return data is List ? data : const [];
  }

  /// `PUT /api/assistant/conversations/{id}` → 重命名会话。
  ///
  /// 标题上限 32 字由后端校验（与自动生成标题同一限制），前端也截断一次，
  /// 避免用户输入超长后收到 400。
  Future<void> renameConversation(String conversationId, String title) async {
    await _client.request<void>(
      '/api/assistant/conversations/${Uri.encodeComponent(conversationId)}',
      method: 'PUT',
      data: {'title': title},
    );
  }

  /// `DELETE /api/assistant/conversations/{id}`（硬删除）
  Future<void> deleteConversation(String conversationId) async {
    await _client.request<dynamic>(
      '/api/assistant/conversations/${Uri.encodeComponent(conversationId)}',
      method: 'DELETE',
    );
  }
}
