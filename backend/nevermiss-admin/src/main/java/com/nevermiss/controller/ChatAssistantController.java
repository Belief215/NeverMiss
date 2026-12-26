package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.dto.assistant.AssistantChatMessageDTO;
import com.nevermiss.model.dto.assistant.AssistantChatRequestDTO;
import com.nevermiss.model.dto.assistant.AssistantConversationRenameDTO;
import com.nevermiss.model.vo.AssistantChatResponseVO;
import com.nevermiss.model.vo.AssistantConversationVO;
import com.nevermiss.model.vo.AssistantEventVO;
import com.nevermiss.model.vo.AssistantMessageVO;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.AssistantConversationService;
import com.nevermiss.service.ai.AiServiceClient;
import com.nevermiss.service.ai.AiServiceStreamClient;
import com.nevermiss.service.model.AccountAccessScope;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

import java.io.IOException;
import java.util.Collections;
import java.util.Objects;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicBoolean;

import cn.hutool.json.JSONArray;
import cn.hutool.json.JSONObject;

/**
 * Assistant chat entry point.
 *
 * Identity comes from JWT and the visible group scope is resolved server-side,
 * so the client can never widen its own data access.
 */
@Slf4j
@Tag(name = "AI 智能助理")
@RestController
@RequestMapping("/api/assistant")
public class ChatAssistantController {

    /** Long enough for a full reasoning + answer run; the SseEmitter default is only 30s. */
    private static final long SSE_TIMEOUT_MS = 300_000L;

    /** Dedicated pool: SSE work must not exhaust the servlet container's threads. */
    private final ExecutorService executor = Executors.newCachedThreadPool(runnable -> {
        Thread thread = new Thread(runnable, "assistant-sse");
        thread.setDaemon(true);
        return thread;
    });

    @Autowired
    private AiServiceClient aiServiceClient;

    @Autowired
    private AiServiceStreamClient streamClient;

    @Autowired
    private AccountAccessScopeService accountAccessScopeService;

    @Autowired
    private AssistantConversationService assistantConversationService;

    @Operation(summary = "查询当前账号的会话列表")
    @GetMapping("/conversations")
    public Result<PageDTO<AssistantConversationVO>> listConversations(
            @RequestParam(defaultValue = "1") int current,
            @RequestParam(defaultValue = "20") int size) {
        Long accountId = CurrentUserContext.requireAccountId();
        return Result.success(assistantConversationService.listConversations(accountId, current, size));
    }

    @Operation(summary = "查询会话详情消息")
    @GetMapping("/conversations/{conversationId}")
    public Result<List<AssistantMessageVO>> getConversation(
            @PathVariable String conversationId) {
        Long accountId = CurrentUserContext.requireAccountId();
        return Result.success(assistantConversationService.getConversationMessages(accountId, conversationId));
    }

    @Operation(summary = "重命名会话")
    @PutMapping("/conversations/{conversationId}")
    public Result<Void> renameConversation(
            @PathVariable String conversationId,
            @Valid @RequestBody AssistantConversationRenameDTO request) {
        Long accountId = CurrentUserContext.requireAccountId();
        assistantConversationService.renameConversation(accountId, conversationId, request.getTitle());
        return Result.success(null);
    }

    @Operation(summary = "删除会话（硬删除）")
    @DeleteMapping("/conversations/{conversationId}")
    public Result<Void> deleteConversation(@PathVariable String conversationId) {
        Long accountId = CurrentUserContext.requireAccountId();
        assistantConversationService.deleteConversation(accountId, conversationId);
        return Result.success(null);
    }

    @Operation(summary = "与智能助理对话（只读）")
    @PostMapping("/chat")
    public Result<AssistantChatResponseVO> chat(@Valid @RequestBody AssistantChatRequestDTO request) {
        Long accountId = CurrentUserContext.requireAccountId();
        AccountAccessScope scope = accountAccessScopeService.resolveScope(accountId);
        List<Long> groupIds = scope == null || scope.monitoringGroupIds() == null
                ? Collections.emptyList()
                : scope.monitoringGroupIds();

        if (groupIds.isEmpty()) {
            AssistantChatResponseVO empty = new AssistantChatResponseVO();
            empty.setConversationId(request.getConversationId());
            empty.setEvents(Collections.emptyList());
            empty.setCitations(Collections.emptyList());
            empty.setTurns(0);
            return Result.success(empty);
        }

        AssistantChatResponseVO response = aiServiceClient.chatAssistant(request, accountId, groupIds);
        if (response.getConversationId() == null) {
            response.setConversationId(request.getConversationId());
        }

        persistExchange(request, response, accountId);
        return Result.success(response);
    }

    /**
     * Streaming twin of {@link #chat}. Forwards the harness event stream to the
     * browser as Server-Sent Events.
     *
     * Threading note: {@code CurrentUserContext} is a ThreadLocal that the JWT
     * filter clears when the request thread returns. Everything derived from the
     * request (account id, visible group scope) is therefore resolved here on the
     * request thread and captured into the async task; the task itself must never
     * call {@code requireAccountId()}.
     */
    @Operation(summary = "与智能助理流式对话（只读）")
    @PostMapping(value = "/chat/stream", produces = MediaType.TEXT_EVENT_STREAM_VALUE)
    public SseEmitter chatStream(@Valid @RequestBody AssistantChatRequestDTO request) {
        Long accountId = CurrentUserContext.requireAccountId();
        AccountAccessScope scope = accountAccessScopeService.resolveScope(accountId);
        List<Long> groupIds = scope == null || scope.monitoringGroupIds() == null
                ? Collections.emptyList()
                : scope.monitoringGroupIds();

        // Long timeout: the default SseEmitter timeout (30s) would cut long answers.
        SseEmitter emitter = new SseEmitter(SSE_TIMEOUT_MS);
        AtomicBoolean cancelled = new AtomicBoolean(false);
        emitter.onCompletion(() -> cancelled.set(true));
        emitter.onTimeout(() -> cancelled.set(true));
        emitter.onError(throwable -> cancelled.set(true));

        if (groupIds.isEmpty()) {
            // No visible groups: nothing to answer from. Terminate cleanly.
            try {
                emitter.send(SseEmitter.event().name("done").data(
                        new JSONObject()
                                .set("citations", new JSONArray())
                                .set("reasoning", "")
                                .set("text", "")
                                .set("thinkingDurationMs", 0)
                                .toString(), MediaType.APPLICATION_JSON));
            } catch (IOException ignored) {
                // Client already gone; nothing to report.
            }
            emitter.complete();
            return emitter;
        }

        executor.execute(() -> runStream(request, accountId, groupIds, emitter, cancelled));
        return emitter;
    }

    /**
     * Forwards upstream frames while accumulating the reply, then persists the
     * exchange once the stream terminates.
     */
    private void runStream(AssistantChatRequestDTO request, Long accountId, List<Long> groupIds,
                           SseEmitter emitter, AtomicBoolean cancelled) {
        StreamAccumulator acc = new StreamAccumulator();
        AtomicBoolean terminalSent = new AtomicBoolean(false);
        // Separate from `terminalSent` (which the error path also sets): only a
        // successful `done` means there is a complete answer worth persisting.
        AtomicBoolean terminalDone = new AtomicBoolean(false);

        try {
            streamClient.streamAssistant(request, accountId, groupIds, event -> {
                if (cancelled.get()) {
                    return;
                }
                try {
                    switch (event.event()) {
                        case "thinking_delta" -> {
                            acc.reasoning.append(event.data().getStr("text", ""));
                            forward(emitter, "thinking_delta", event.data());
                        }
                        case "text_delta" -> {
                            acc.answer.append(event.data().getStr("content", ""));
                            forward(emitter, "text_delta", event.data());
                        }
                        case "tool_call" -> forward(emitter, "tool_call", event.data());
                        case "document_proposal" -> {
                            // 提案必须原样转发。此前这个事件没有 case，落进
                            // default 被静默丢弃：模型产出了方案，前端却收不到，
                            // 「确认生成」按钮在主路径（流式）上永远不出现——
                            // 只有触发兜底缓冲时才正常。
                            forward(emitter, "document_proposal", event.data());
                        }
                        case "done" -> {
                            JSONArray upstreamCitations = event.data().getJSONArray("citations");
                            if (upstreamCitations != null) {
                                acc.citations = upstreamCitations;
                            }
                            acc.thinkingDurationMs = event.data().getInt("thinkingDurationMs");
                            // The upstream accumulated payload is authoritative: it
                            // carries the final formatting (turn separators, trimming)
                            // that progressive deltas cannot know yet.
                            String finalReasoning = event.data().getStr("reasoning");
                            String finalText = event.data().getStr("text");
                            if (finalReasoning != null) {
                                acc.reasoning.setLength(0);
                                acc.reasoning.append(finalReasoning);
                            }
                            if (finalText != null) {
                                acc.answer.setLength(0);
                                acc.answer.append(finalText);
                            }

                            JSONObject done = new JSONObject();
                            done.set("citations", acc.citations);
                            done.set("reasoning", acc.reasoning.toString());
                            done.set("text", acc.answer.toString());
                            done.set("thinkingDurationMs",
                                    acc.thinkingDurationMs == null ? 0 : acc.thinkingDurationMs);
                            terminalSent.set(true);
                            terminalDone.set(true);
                            forward(emitter, "done", done);
                        }
                        case "error" -> {
                            String message = event.data().getStr("message", "AI assistant execution failed");
                            terminalSent.set(true);
                            forward(emitter, "error", new JSONObject().set("message", message));
                        }
                        default -> {
                            // Unknown event names are ignored: forward-compatible.
                        }
                    }
                } catch (IOException clientGone) {
                    cancelled.set(true);
                }
            }, cancelled::get);

            if (!terminalSent.get() && !cancelled.get()) {
                // Upstream ended without a terminal event: fail closed so the
                // client never waits forever on a half-finished stream.
                forward(emitter, "error", new JSONObject().set("message", "AI assistant stream ended unexpectedly"));
            }
        } catch (Exception failure) {
            // T3: exactly one terminal event per stream. If `done` already went
            // out, a late upstream failure must not append a second terminal
            // event, or the client would treat a complete answer as failed.
            if (!cancelled.get() && !terminalSent.get()) {
                try {
                    forward(emitter, "error", new JSONObject().set("message", "AI assistant execution failed"));
                } catch (IOException ignored) {
                    // Client already gone.
                }
            }
        }

        // Persist whenever the turn actually completed, even if the client has
        // already disconnected. `cancelled` means "stop forwarding", not "discard
        // the answer": a client that closes the stream right after receiving
        // `done` (the normal case) must not cost the user their conversation
        // history. Only a turn with no terminal `done` is abandoned.
        if (terminalDone.get()) {
            persistStreamedExchange(request, accountId, acc);
        }

        try {
            emitter.complete();
        } catch (Exception ignored) {
            // Emitter already terminated by the client.
        }
    }

    /** Mutable accumulator for one streamed run. */
    private static final class StreamAccumulator {
        private final StringBuilder reasoning = new StringBuilder();
        private final StringBuilder answer = new StringBuilder();
        private JSONArray citations = new JSONArray();
        private Integer thinkingDurationMs;
    }

    private void forward(SseEmitter emitter, String name, JSONObject data) throws IOException {
        emitter.send(SseEmitter.event().name(name).data(data.toString(), MediaType.APPLICATION_JSON));
    }

    private void persistStreamedExchange(AssistantChatRequestDTO request, Long accountId, StreamAccumulator acc) {
        String question = request.getMessages().stream()
                .filter(message -> "user".equals(message.getRole()))
                .map(AssistantChatMessageDTO::getContent)
                .reduce((first, second) -> second)
                .orElse(null);
        if (question == null || question.isBlank()) {
            return;
        }

        String citationsJson = acc.citations == null || acc.citations.isEmpty() ? null : acc.citations.toString();

        try {
            assistantConversationService.recordExchange(
                    accountId,
                    request.getConversationId(),
                    null,
                    question,
                    acc.answer.toString(),
                    citationsJson,
                    acc.reasoning.toString(),
                    acc.thinkingDurationMs
            );
        } catch (Exception persistenceFailure) {
            // Best-effort so the user keeps their answer, but never silent: a
            // schema drift swallowed here once made all conversation history
            // vanish with no trace in the logs.
            log.warn("assistant exchange persistence failed conversationId={} accountId={}",
                    request.getConversationId(), accountId, persistenceFailure);
        }
    }

    /**
     * Best-effort persistence: a storage failure must never break the answer
     * the user already received.
     */
    private void persistExchange(AssistantChatRequestDTO request,
                                 AssistantChatResponseVO response,
                                 Long accountId) {
        String question = request.getMessages().stream()
                .filter(message -> "user".equals(message.getRole()))
                .map(AssistantChatMessageDTO::getContent)
                .reduce((first, second) -> second)
                .orElse(null);
        if (question == null || question.isBlank()) {
            return;
        }

        String answer = response.getEvents() == null ? "" : response.getEvents().stream()
                .filter(event -> "text".equals(event.getType()))
                .map(event -> event.getContent() instanceof String s ? s : null)
                .filter(Objects::nonNull)
                .reduce((first, second) -> second)
                .orElse("");

        String citationsJson = null;
        if (response.getCitations() != null && !response.getCitations().isEmpty()) {
            citationsJson = cn.hutool.json.JSONUtil.toJsonStr(response.getCitations());
        }

        // Same reasoning capture as the streaming path, so the fallback route does
        // not silently lose the chain-of-thought.
        String reasoning = null;
        Integer thinkingDurationMs = null;
        if (response.getEvents() != null) {
            for (AssistantEventVO event : response.getEvents()) {
                if ("thinking".equals(event.getType())) {
                    reasoning = event.getText();
                    thinkingDurationMs = event.getDurationMs();
                    break;
                }
            }
        }

        try {
            assistantConversationService.recordExchange(
                    accountId,
                    request.getConversationId(),
                    null,
                    question,
                    answer,
                    citationsJson,
                    reasoning,
                    thinkingDurationMs
            );
        } catch (Exception persistenceFailure) {
            // Same contract as the streaming path: never break the answer, but
            // never hide a storage failure either.
            log.warn("assistant exchange persistence failed conversationId={} accountId={}",
                    request.getConversationId(), accountId, persistenceFailure);
        }
    }
}
