/// 助理对话的消息模型。对应 `AssistantHub.vue` 里 6 个 `createXxxMessage`
/// 工厂与 `ChatMessageList.vue` 的 `turns` 分组。
///
/// **为什么用 sealed class 而不是一个大对象**：H5 用 `kind` 字段区分
/// thinking / tool_call / text / error，但渲染时每种消息用到的字段完全不同，
/// 用可空字段堆在一个类里会得到大量"这个字段在这种消息里无意义"的隐式约定。
/// 密封类让编译器强制在 `switch` 中处理全部情况。
library;

import 'package:flutter/foundation.dart';

/// 消息角色。
enum ChatRole { user, ai }

/// 消息状态。H5 用 `status: 'streaming' | 'done' | 'failed'`。
enum ChatStatus { streaming, done, failed }

/// 工具调用状态。
enum ToolStatus { running, success, failed }

@immutable
sealed class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.status,
  });

  final String id;
  final ChatRole role;
  final ChatStatus status;

  ChatMessage copyWith({ChatStatus? status});
}

/// 用户消息。可携带参考文件（发送时随消息展示）。
class UserMessage extends ChatMessage {
  const UserMessage({
    required super.id,
    required this.content,
    this.references = const [],
  }) : super(role: ChatRole.user, status: ChatStatus.done);

  final String content;
  final List<Map<String, dynamic>> references;

  @override
  UserMessage copyWith({ChatStatus? status}) =>
      UserMessage(id: id, content: content, references: references);
}

/// 助理正文。流式时 [streaming] 为 true。
class AssistantTextMessage extends ChatMessage {
  const AssistantTextMessage({
    required super.id,
    required this.content,
    required super.status,
    this.citations = const [],
    this.streaming = false,
  }) : super(role: ChatRole.ai);

  final String content;
  final List<Map<String, dynamic>> citations;

  /// 是否仍在流式（用于 Markdown 渲染节流与光标提示）。
  final bool streaming;

  AssistantTextMessage copyWithText({
    String? content,
    ChatStatus? status,
    List<Map<String, dynamic>>? citations,
    bool? streaming,
  }) {
    return AssistantTextMessage(
      id: id,
      content: content ?? this.content,
      status: status ?? this.status,
      citations: citations ?? this.citations,
      streaming: streaming ?? this.streaming,
    );
  }

  @override
  AssistantTextMessage copyWith({ChatStatus? status}) =>
      copyWithText(status: status);
}

/// 思考链。
///
/// [collapsed] 是**展示态**，[userToggled] 记录用户是否手动操作过——
/// 用于"回答开始时自动折叠，但用户已手动展开则不折叠"（见 runConversation
/// 的 `collapseThinking`）。
class ThinkingMessage extends ChatMessage {
  const ThinkingMessage({
    required super.id,
    required this.thinkingText,
    required super.status,
    this.durationMs = 0,
    this.collapsed = false,
    this.userToggled = false,
  }) : super(role: ChatRole.ai);

  final String thinkingText;
  final int durationMs;
  final bool collapsed;
  final bool userToggled;

  ThinkingMessage copyWithThinking({
    String? thinkingText,
    ChatStatus? status,
    int? durationMs,
    bool? collapsed,
    bool? userToggled,
  }) {
    return ThinkingMessage(
      id: id,
      thinkingText: thinkingText ?? this.thinkingText,
      status: status ?? this.status,
      durationMs: durationMs ?? this.durationMs,
      collapsed: collapsed ?? this.collapsed,
      userToggled: userToggled ?? this.userToggled,
    );
  }

  @override
  ThinkingMessage copyWith({ChatStatus? status}) => copyWithThinking(status: status);
}

/// 工具调用行。对应 H5 `kind: 'tool_call'`。
class ToolCallMessage extends ChatMessage {
  const ToolCallMessage({
    required super.id,
    required this.toolName,
    required this.label,
    required this.toolStatus,
    this.summary = '',
    required super.status,
  }) : super(role: ChatRole.ai);

  final String toolName;
  final String label;
  final ToolStatus toolStatus;
  final String summary;

  @override
  ToolCallMessage copyWith({ChatStatus? status}) => ToolCallMessage(
        id: id,
        toolName: toolName,
        label: label,
        toolStatus: toolStatus,
        summary: summary,
        status: status ?? this.status,
      );
}

/// 错误消息。可重试。
class ErrorMessage extends ChatMessage {
  const ErrorMessage({
    required super.id,
    required this.errorText,
    this.retryable = true,
  }) : super(role: ChatRole.ai, status: ChatStatus.failed);

  final String errorText;
  final bool retryable;

  @override
  ErrorMessage copyWith({ChatStatus? status}) =>
      ErrorMessage(id: id, errorText: errorText, retryable: retryable);
}

/// 一个回合：用户提问 + 助理的思考/工具/正文/错误。
///
/// 对应 H5 `ChatMessageList.vue` 的 `turns` computed：助理消息**合并到同一个
/// 回合**，而不是每类消息各占一行。这是"回答"作为一个整体的呈现方式。
class ChatTurn {
  ChatTurn({
    required this.key,
    required this.role,
    this.user,
    this.thinking,
    this.tools = const [],
    this.text,
    this.error,
  });

  final String key;
  final ChatRole role;
  UserMessage? user;
  ThinkingMessage? thinking;
  List<ToolCallMessage> tools;
  AssistantTextMessage? text;
  ErrorMessage? error;
}

/// 把扁平消息列表按 H5 规则分组成回合。
///
/// H5 的分组条件（`ChatMessageList.vue` 第 97 行）：
/// 遇到 user 消息则开新回合；助理消息在**同一回合内已有的 thinking/text
/// 重复出现时**也开新回合——即一个回合最多一个思考块、一个正文块。
List<ChatTurn> groupIntoTurns(List<ChatMessage> messages) {
  final turns = <ChatTurn>[];

  for (final message in messages) {
    if (message is UserMessage) {
      turns.add(ChatTurn(key: message.id, role: ChatRole.user, user: message));
      continue;
    }

    var turn = turns.isNotEmpty ? turns.last : null;
    final needsNewTurn = turn == null ||
        turn.role != ChatRole.ai ||
        (message is ThinkingMessage && turn.thinking != null) ||
        (message is AssistantTextMessage && turn.text != null);
    if (needsNewTurn) {
      turn = ChatTurn(key: message.id, role: ChatRole.ai);
      turns.add(turn);
    }

    switch (message) {
      case ThinkingMessage():
        turn.thinking = message;
      case ToolCallMessage():
        turn.tools = [...turn.tools, message];
      case ErrorMessage():
        turn.error = message;
      case AssistantTextMessage():
        turn.text = message;
      case UserMessage():
        break; // 上面已处理
    }
  }

  return turns;
}

/// 「相对时间」文案。对应 H5 `AssistantHub.vue` 的 `formatTimeAgo`。
///
/// 逐项对齐 H5 的分档（注意 H5 **不带空格**，且满 1 天显示「昨天」）：
/// <1 分钟「刚刚」→ <60 分钟「N分钟前」→ <24 小时「N小时前」
/// → 恰好 1 天「昨天」→ <30 天「N天前」→ 否则「M月 D」。
String conversationTimeAgo(DateTime? time, {DateTime? now}) {
  if (time == null) return '';
  final current = now ?? DateTime.now();
  final diff = current.difference(time);
  final minutes = diff.inMinutes;
  if (minutes < 1) return '刚刚';
  if (minutes < 60) return '$minutes分钟前';
  final hours = minutes ~/ 60;
  if (hours < 24) return '$hours小时前';
  final days = hours ~/ 24;
  if (days == 1) return '昨天';
  if (days < 30) return '$days天前';
  // H5：`${month}月 ${day}`（月与日之间有一个空格）。
  return '${time.month}月 ${time.day}';
}

/// 会话的时间分组标签。对应 H5 `groupLabelFor`。
///
/// H5 分**五组**（此前我漏了中间两组，导致 7–30 天内的会话落进「更早」）：
/// 今天 → 昨天 → 上周（7 天内）→ 过去 30 天 → 更早。
String conversationGroupLabel(DateTime? time, {DateTime? now}) {
  if (time == null) return '更早';
  final current = now ?? DateTime.now();
  // H5 以「今天 0 点」为基准，而不是当前时刻，避免同一天内因时辰产生分歧。
  final startOfToday = DateTime(current.year, current.month, current.day);
  final elapsed = startOfToday.difference(
    DateTime(time.year, time.month, time.day),
  );
  final days = elapsed.inDays;
  if (time.isBefore(startOfToday)) {
    // 落在今天之前：按整天差判断。
    if (days <= 1) return '昨天';
    if (days <= 7) return '上周';
    if (days <= 30) return '过去 30 天';
    return '更早';
  }
  return '今天';
}

/// 分组展示顺序。H5 `conversationGroups` 里固定为这五项。
const List<String> kConversationGroupOrder = [
  '今天',
  '昨天',
  '上周',
  '过去 30 天',
  '更早',
];

/// 生成新会话 ID。对应 H5 `AssistantHub.vue` 的
/// `activeSessionId = session-${Date.now()}`。
///
/// **为什么必须由客户端在新建时就生成**：后端的 `recordExchange` 依据请求里的
/// `conversationId` 建立会话记录。若新建时不带 ID，会话永远不会出现在历史
/// 列表里——这是真实发生过的缺陷（手机建的会话看不见，H5 建的却能看到）。
///
/// 格式必须与 H5 一致，否则同一会话在两端会被视为两个。
String newConversationId({DateTime? now}) {
  final ms = (now ?? DateTime.now()).millisecondsSinceEpoch;
  return 'session-$ms';
}
