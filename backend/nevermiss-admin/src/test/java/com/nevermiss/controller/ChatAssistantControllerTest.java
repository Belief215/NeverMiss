package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.common.security.CurrentUser;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.assistant.AssistantChatMessageDTO;
import com.nevermiss.model.dto.assistant.AssistantChatRequestDTO;
import com.nevermiss.model.vo.AssistantChatResponseVO;
import com.nevermiss.model.vo.AssistantEventVO;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.vo.AssistantConversationVO;
import com.nevermiss.model.vo.AssistantMessageVO;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.AssistantConversationService;
import com.nevermiss.service.ai.AiServiceClient;
import com.nevermiss.service.ai.AiServiceStreamClient;
import com.nevermiss.service.model.AccountAccessScope;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class ChatAssistantControllerTest {

    @AfterEach
    void tearDown() {
        CurrentUserContext.clear();
    }

    @Test
    void chatResolvesScopeFromJwtAndDelegatesToAiClient() {
        CapturingAiClient aiClient = new CapturingAiClient();
        ChatAssistantController controller = controller(aiClient, List.of(10L, 20L));
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        Result<AssistantChatResponseVO> result = controller.chat(request());

        assertEquals(200, result.getCode());
        assertEquals(900L, aiClient.lastAccountId);
        assertEquals(List.of(10L, 20L), aiClient.lastGroupIds);
        assertEquals(1, result.getData().getEvents().size());
        assertEquals("session-1", result.getData().getConversationId());
    }

    @Test
    void chatShortCircuitsWhenNoVisibleGroups() {
        CapturingAiClient aiClient = new CapturingAiClient();
        ChatAssistantController controller = controller(aiClient, List.of());
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        Result<AssistantChatResponseVO> result = controller.chat(request());

        assertEquals(200, result.getCode());
        assertNull(aiClient.lastAccountId, "AI service must not be called without visible groups");
        assertNotNull(result.getData());
        assertEquals(0, result.getData().getEvents().size());
        assertEquals("session-1", result.getData().getConversationId());
    }

    @Test
    void listConversationsUsesJwtAccount() {
        CapturingAiClient aiClient = new CapturingAiClient();
        ChatAssistantController controller = controller(aiClient, List.of(10L));
        CapturingConversationService service = new CapturingConversationService();
        ReflectionTestUtils.setField(controller, "assistantConversationService", service);
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        controller.listConversations(1, 20);

        assertEquals(900L, service.lastAccountId);
    }

    @Test
    void deleteConversationUsesJwtAccount() {
        CapturingAiClient aiClient = new CapturingAiClient();
        ChatAssistantController controller = controller(aiClient, List.of(10L));
        CapturingConversationService service = new CapturingConversationService();
        ReflectionTestUtils.setField(controller, "assistantConversationService", service);
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        controller.deleteConversation("session-1");

        assertEquals(900L, service.lastAccountId);
        assertEquals("session-1", service.lastConversationId);
    }

    @Test
    void chatStreamCapturesReasoningEvenAfterRequestThreadContextIsCleared() throws Exception {
        CapturingConversationService service = new CapturingConversationService();
        ChatAssistantController controller = controller(new CapturingAiClient(), List.of(10L));
        ReflectionTestUtils.setField(controller, "assistantConversationService", service);
        ReflectionTestUtils.setField(controller, "streamClient", streamingClient());
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        controller.chatStream(request());

        // The request thread is done and its ThreadLocal is gone. The async task
        // must still complete, because account scope was captured up front.
        CurrentUserContext.clear();

        assertTrue(service.awaitExchange(), "streaming task must persist the exchange");
        assertEquals(900L, service.lastAccountId);
        assertEquals("先查任务，再汇总。", service.lastReasoning);
        assertEquals(1500, service.lastThinkingDurationMs);
    }

    @Test
    void chatStreamShortCircuitsWhenNoVisibleGroups() {
        CapturingConversationService service = new CapturingConversationService();
        ChatAssistantController controller = controller(new CapturingAiClient(), List.of());
        ReflectionTestUtils.setField(controller, "assistantConversationService", service);
        ReflectionTestUtils.setField(controller, "streamClient", streamingClient());
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        controller.chatStream(request());

        // No visible groups: nothing to ask the model, nothing to persist.
        assertEquals(null, service.lastAccountId);
    }

    /**
     * T3: exactly one terminal event per stream. A failure after `done` must not
     * append a second terminal event, otherwise the client marks a complete
     * answer as failed and re-renders it.
     */
    @Test
    void chatStreamSendsOnlyOneTerminalEventWhenUpstreamFailsAfterDone() throws Exception {
        CapturingConversationService service = new CapturingConversationService();
        ChatAssistantController controller = controller(new CapturingAiClient(), List.of(10L));
        ReflectionTestUtils.setField(controller, "assistantConversationService", service);
        ReflectionTestUtils.setField(controller, "streamClient", new AiServiceStreamClient() {
            @Override
            public void streamAssistant(AssistantChatRequestDTO request, Long accountId, List<Long> groupIds,
                                        java.util.function.Consumer<StreamEvent> onEvent,
                                        java.util.function.BooleanSupplier isCancelled) throws java.io.IOException {
                onEvent.accept(new StreamEvent("text_delta",
                        new cn.hutool.json.JSONObject().set("content", "完整回答")));
                onEvent.accept(new StreamEvent("done", new cn.hutool.json.JSONObject()
                        .set("citations", new cn.hutool.json.JSONArray())
                        .set("reasoning", "思考")
                        .set("text", "完整回答")
                        .set("thinkingDurationMs", 500)));
                // Upstream connection resets while draining the tail.
                throw new java.io.IOException("connection reset");
            }
        });

        String body = drainStream(controller);

        // Count real terminal frames on the wire, not just behaviour.
        int terminals = countOccurrences(body, "event:done") + countOccurrences(body, "event:error");
        assertEquals(1, terminals, "exactly one terminal event allowed, wire was: " + body);
        assertTrue(body.contains("event:done"), "the completed answer must remain a done event");
        assertTrue(service.awaitExchange(), "a completed turn must still be persisted");
        assertEquals("完整回答", service.lastAssistantAnswer);
    }

    /** A mid-answer failure (no done yet) must still report a terminal error. */
    @Test
    void chatStreamReportsErrorWhenUpstreamFailsBeforeDone() throws Exception {
        ChatAssistantController controller = controller(new CapturingAiClient(), List.of(10L));
        ReflectionTestUtils.setField(controller, "assistantConversationService", new CapturingConversationService());
        ReflectionTestUtils.setField(controller, "streamClient", new AiServiceStreamClient() {
            @Override
            public void streamAssistant(AssistantChatRequestDTO request, Long accountId, List<Long> groupIds,
                                        java.util.function.Consumer<StreamEvent> onEvent,
                                        java.util.function.BooleanSupplier isCancelled) throws java.io.IOException {
                onEvent.accept(new StreamEvent("text_delta",
                        new cn.hutool.json.JSONObject().set("content", "半截回答")));
                throw new java.io.IOException("connection reset");
            }
        });

        String body = drainStream(controller);

        assertEquals(1, countOccurrences(body, "event:done") + countOccurrences(body, "event:error"),
                "exactly one terminal event allowed");
        assertTrue(body.contains("event:error"), "an unfinished turn must terminate with error");
    }

    /**
     * A client that closes the stream immediately after `done` (the normal case)
     * must not cost the user their conversation history. `cancelled` means "stop
     * forwarding", not "discard the answer".
     */
    @Test
    void chatStreamPersistsEvenWhenClientDisconnectsRightAfterDone() throws Exception {
        CapturingConversationService service = new CapturingConversationService();
        ChatAssistantController controller = controller(new CapturingAiClient(), List.of(10L));
        ReflectionTestUtils.setField(controller, "assistantConversationService", service);
        ReflectionTestUtils.setField(controller, "streamClient", new AiServiceStreamClient() {
            @Override
            public void streamAssistant(AssistantChatRequestDTO request, Long accountId, List<Long> groupIds,
                                        java.util.function.Consumer<StreamEvent> onEvent,
                                        java.util.function.BooleanSupplier isCancelled) {
                onEvent.accept(new StreamEvent("text_delta",
                        new cn.hutool.json.JSONObject().set("content", "完整回答")));
                onEvent.accept(new StreamEvent("done", new cn.hutool.json.JSONObject()
                        .set("citations", new cn.hutool.json.JSONArray())
                        .set("reasoning", "思考")
                        .set("text", "完整回答")
                        .set("thinkingDurationMs", 500)));
            }
        });

        drainStream(controller);

        assertTrue(service.awaitExchange(),
                "a completed turn must be persisted even if the client is already gone");
        assertEquals("完整回答", service.lastAssistantAnswer);
    }

    /** A turn that failed before `done` has no answer worth storing. */
    @Test
    void chatStreamDoesNotPersistWhenNoDoneArrived() throws Exception {
        CapturingConversationService service = new CapturingConversationService();
        ChatAssistantController controller = controller(new CapturingAiClient(), List.of(10L));
        ReflectionTestUtils.setField(controller, "assistantConversationService", service);
        ReflectionTestUtils.setField(controller, "streamClient", new AiServiceStreamClient() {
            @Override
            public void streamAssistant(AssistantChatRequestDTO request, Long accountId, List<Long> groupIds,
                                        java.util.function.Consumer<StreamEvent> onEvent,
                                        java.util.function.BooleanSupplier isCancelled) throws java.io.IOException {
                onEvent.accept(new StreamEvent("text_delta",
                        new cn.hutool.json.JSONObject().set("content", "半截")));
                throw new java.io.IOException("reset");
            }
        });

        drainStream(controller);

        assertFalse(service.exchangeLatch.await(300, java.util.concurrent.TimeUnit.MILLISECONDS),
                "an unfinished turn must not be persisted as a conversation");
    }

    /** Drives the SSE endpoint through MockMvc and returns the literal wire body. */
    private String drainStream(ChatAssistantController controller) throws Exception {
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));
        org.springframework.test.web.servlet.MockMvc mockMvc =
                org.springframework.test.web.servlet.setup.MockMvcBuilders.standaloneSetup(controller).build();

        org.springframework.test.web.servlet.MvcResult async = mockMvc.perform(
                org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                        .post("/api/assistant/chat/stream")
                        .contentType(org.springframework.http.MediaType.APPLICATION_JSON)
                        .content("{\"conversationId\":\"session-1\",\"messages\":[{\"role\":\"user\",\"content\":\"今天有哪些任务？\"}]}"))
                .andReturn();

        org.springframework.test.web.servlet.MvcResult result = mockMvc.perform(
                org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch(async)).andReturn();
        return result.getResponse().getContentAsString();
    }

    private int countOccurrences(String haystack, String needle) {
        int count = 0, idx = 0;
        while ((idx = haystack.indexOf(needle, idx)) != -1) { count++; idx += needle.length(); }
        return count;
    }

    /** Emits a realistic frame sequence, including fragmented reasoning. */
    private AiServiceStreamClient streamingClient() {
        return new AiServiceStreamClient() {
            @Override
            public void streamAssistant(AssistantChatRequestDTO request, Long accountId, List<Long> groupIds,
                                        java.util.function.Consumer<StreamEvent> onEvent,
                                        java.util.function.BooleanSupplier isCancelled) {
                onEvent.accept(new StreamEvent("thinking_delta",
                        new cn.hutool.json.JSONObject().set("text", "先查任务，")));
                onEvent.accept(new StreamEvent("tool_call", new cn.hutool.json.JSONObject()
                        .set("tool", "query_tasks").set("label", "查询任务")
                        .set("status", "success").set("summary", "找到 3 条结果")));
                onEvent.accept(new StreamEvent("thinking_delta",
                        new cn.hutool.json.JSONObject().set("text", "再汇总。")));
                onEvent.accept(new StreamEvent("text_delta",
                        new cn.hutool.json.JSONObject().set("content", "今天有 3 项任务。")));
                onEvent.accept(new StreamEvent("done", new cn.hutool.json.JSONObject()
                        .set("citations", new cn.hutool.json.JSONArray())
                        .set("reasoning", "先查任务，再汇总。")
                        .set("text", "今天有 3 项任务。")
                        .set("thinkingDurationMs", 1500)));
            }
        };
    }

    private AssistantChatRequestDTO request() {
        AssistantChatMessageDTO message = new AssistantChatMessageDTO();
        message.setRole("user");
        message.setContent("今天有哪些任务？");

        AssistantChatRequestDTO request = new AssistantChatRequestDTO();
        request.setConversationId("session-1");
        request.setMessages(List.of(message));
        return request;
    }

    private ChatAssistantController controller(AiServiceClient aiClient, List<Long> groupIds) {
        ChatAssistantController controller = new ChatAssistantController();
        ReflectionTestUtils.setField(controller, "aiServiceClient", aiClient);
        AccountAccessScopeService scopeService = accountId -> new AccountAccessScope(List.of(1L), groupIds);
        ReflectionTestUtils.setField(controller, "accountAccessScopeService", scopeService);
        return controller;
    }

    private static class CapturingConversationService implements AssistantConversationService {
        final java.util.concurrent.CountDownLatch exchangeLatch = new java.util.concurrent.CountDownLatch(1);
        volatile Long lastAccountId;
        volatile String lastConversationId;
        volatile String lastReasoning;
        volatile Integer lastThinkingDurationMs;
        volatile String lastAssistantAnswer;

        boolean awaitExchange() throws InterruptedException {
            return exchangeLatch.await(5, java.util.concurrent.TimeUnit.SECONDS);
        }

        @Override
        public PageDTO<AssistantConversationVO> listConversations(Long accountId, int current, int size) {
            this.lastAccountId = accountId;
            return PageDTO.empty(1L, 20L);
        }

        @Override
        public List<AssistantMessageVO> getConversationMessages(Long accountId, String conversationId) {
            this.lastAccountId = accountId;
            this.lastConversationId = conversationId;
            return List.of();
        }

        @Override
        public void renameConversation(Long accountId, String conversationId, String title) {
            this.lastAccountId = accountId;
            this.lastConversationId = conversationId;
        }

        @Override
        public void deleteConversation(Long accountId, String conversationId) {
            this.lastAccountId = accountId;
            this.lastConversationId = conversationId;
        }

        @Override
        public void recordExchange(Long accountId, String conversationId, String tenantId,
                                   String userQuestion, String assistantAnswer, String citationsJson,
                                   String reasoning, Integer thinkingDurationMs) {
            this.lastAccountId = accountId;
            this.lastConversationId = conversationId;
            this.lastReasoning = reasoning;
            this.lastThinkingDurationMs = thinkingDurationMs;
            this.lastAssistantAnswer = assistantAnswer;
            exchangeLatch.countDown();
        }
    }

    private static class CapturingAiClient implements AiServiceClient {
        Long lastAccountId;
        List<Long> lastGroupIds;

        @Override
        public List<com.nevermiss.model.dto.AiExtractedItemResultDTO> analyzeGroupMessages(
                com.nevermiss.model.dto.AiBatchRequestDTO request) {
            return List.of();
        }

        @Override
        public String generateDailySummary(com.nevermiss.model.dto.DailySummaryGenerateRequestDTO request) {
            return "";
        }

        @Override
        public AssistantChatResponseVO chatAssistant(AssistantChatRequestDTO request, Long accountId, List<Long> groupIds) {
            this.lastAccountId = accountId;
            this.lastGroupIds = groupIds;
            AssistantEventVO event = new AssistantEventVO();
            event.setType("text");
            event.setContent("ok");
            AssistantChatResponseVO response = new AssistantChatResponseVO();
            response.setConversationId(request.getConversationId());
            response.setEvents(List.of(event));
            response.setCitations(List.of());
            response.setTurns(1);
            return response;
        }
    }
}
