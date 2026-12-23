package com.nevermiss.controller;

import com.nevermiss.common.security.CurrentUser;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.assistant.AssistantChatMessageDTO;
import com.nevermiss.model.dto.assistant.AssistantChatRequestDTO;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.vo.AssistantConversationVO;
import com.nevermiss.model.vo.AssistantMessageVO;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.AssistantConversationService;
import com.nevermiss.service.ai.AiServiceClient;
import com.nevermiss.service.ai.AiServiceStreamClient;
import com.nevermiss.service.model.AccountAccessScope;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.function.BooleanSupplier;
import java.util.function.Consumer;

import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/**
 * Captures the literal SSE bytes the Java layer writes, so the frontend parser is
 * validated against the real wire format rather than an assumption about it.
 */
class AssistantSseWireFormatTest {

    @Test
    void emitsFrontendParsableSseFrames() throws Exception {
        CountDownLatch started = new CountDownLatch(1);
        ChatAssistantController controller = new ChatAssistantController();
        ReflectionTestUtils.setField(controller, "aiServiceClient", noopAiClient());
        ReflectionTestUtils.setField(controller, "assistantConversationService", noopConversationService());
        AccountAccessScopeService scopeService = accountId -> new AccountAccessScope(List.of(1L), List.of(10L));
        ReflectionTestUtils.setField(controller, "accountAccessScopeService", scopeService);
        ReflectionTestUtils.setField(controller, "streamClient", new AiServiceStreamClient() {
            @Override
            public void streamAssistant(AssistantChatRequestDTO request, Long accountId, List<Long> groupIds,
                                        Consumer<StreamEvent> onEvent, BooleanSupplier isCancelled) {
                started.countDown();
                onEvent.accept(new StreamEvent("thinking_delta",
                        new cn.hutool.json.JSONObject().set("text", "先查任务。")));
                onEvent.accept(new StreamEvent("text_delta",
                        new cn.hutool.json.JSONObject().set("content", "今天有 3 项。")));
                onEvent.accept(new StreamEvent("done", new cn.hutool.json.JSONObject()
                        .set("citations", new cn.hutool.json.JSONArray())
                        .set("reasoning", "先查任务。")
                        .set("text", "今天有 3 项。")
                        .set("thinkingDurationMs", 900)));
            }
        });

        MockMvc mockMvc = MockMvcBuilders.standaloneSetup(controller).build();
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        MvcResult async = mockMvc.perform(post("/api/assistant/chat/stream")
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"conversationId\":\"s1\",\"messages\":[{\"role\":\"user\",\"content\":\"今天任务\"}]}"))
                .andReturn();

        assertTrue(started.await(5, TimeUnit.SECONDS), "stream must start");

        MvcResult result = mockMvc.perform(asyncDispatch(async)).andReturn();
        String body = result.getResponse().getContentAsString();

        System.out.println("===== JAVA SSE WIRE FORMAT =====");
        System.out.println(body.replace("\n", "\\n\n"));
        System.out.println("=================================");
        System.out.println("event:done present  : " + body.contains("event:done"));
        System.out.println("data: prefix present: " + body.contains("data:{"));

        assertTrue(body.contains("event:done"), "terminal frame must reach the wire");
        assertTrue(body.contains("data:{"), "data must be written as compact JSON");
    }

    /**
     * 回归：`document_proposal` 曾经**没有对应的 case**，落进 switch 的 default
     * 被静默丢弃。模型产出了方案，前端却收不到，「确认生成」按钮在主路径
     * （流式）上永远不出现——只有触发兜底缓冲时才正常。
     *
     * <p>原用例只发 thinking/text/done，所以这个缺口长期潜伏。这里必须断言
     * **事件名真的出现在线上格式里**；只断言 "done 到达" 无法发现丢事件。
     */
    @Test
    void forwardsDocumentProposalAndToolCallToTheWire() throws Exception {
        CountDownLatch started = new CountDownLatch(1);
        ChatAssistantController controller = new ChatAssistantController();
        ReflectionTestUtils.setField(controller, "aiServiceClient", noopAiClient());
        ReflectionTestUtils.setField(controller, "assistantConversationService", noopConversationService());
        AccountAccessScopeService scopeService = accountId -> new AccountAccessScope(List.of(1L), List.of(10L));
        ReflectionTestUtils.setField(controller, "accountAccessScopeService", scopeService);
        ReflectionTestUtils.setField(controller, "streamClient", new AiServiceStreamClient() {
            @Override
            public void streamAssistant(AssistantChatRequestDTO request, Long accountId, List<Long> groupIds,
                                        Consumer<StreamEvent> onEvent, BooleanSupplier isCancelled) {
                started.countDown();
                onEvent.accept(new StreamEvent("tool_call", new cn.hutool.json.JSONObject()
                        .set("tool", "propose_document")
                        .set("label", "生成文档提案")
                        .set("status", "success")
                        .set("summary", "找到 1 条结果")));
                onEvent.accept(new StreamEvent("document_proposal", new cn.hutool.json.JSONObject()
                        .set("action", "generate_document")
                        .set("referenceFileId", "123")
                        .set("outputKind", "docx")
                        .set("fileName", "周报.docx")));
                onEvent.accept(new StreamEvent("done", new cn.hutool.json.JSONObject()
                        .set("citations", new cn.hutool.json.JSONArray())
                        .set("reasoning", "")
                        .set("text", "已为你准备好方案。")
                        .set("thinkingDurationMs", 100)));
            }
        });

        MockMvc mockMvc = MockMvcBuilders.standaloneSetup(controller).build();
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        MvcResult async = mockMvc.perform(post("/api/assistant/chat/stream")
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"conversationId\":\"s2\",\"messages\":[{\"role\":\"user\",\"content\":\"生成周报\"}]}"))
                .andReturn();

        assertTrue(started.await(5, TimeUnit.SECONDS), "stream must start");

        MvcResult result = mockMvc.perform(asyncDispatch(async)).andReturn();
        String body = result.getResponse().getContentAsString();

        assertTrue(body.contains("event:document_proposal"),
                "提案事件必须到达前端，否则确认按钮不会出现");
        assertTrue(body.contains("event:tool_call"), "工具状态事件必须到达前端");
        // 提案载荷必须原样转发。断言用 ASCII 字段：MockMvc 会 mock 掉
        // getWriter()，中文在此处会退化成 '?'（测试环境产物，非产品缺陷），
        // 用它断言会得到一个与实现无关的假失败。
        assertTrue(body.contains("\"action\":\"generate_document\""),
                "提案动作必须原样转发");
        assertTrue(body.contains("\"outputKind\":\"docx\""), "提案字段必须完整");
        assertTrue(body.contains("\"referenceFileId\":\"123\""), "提案必须携带参考文件");
        assertTrue(body.contains("event:done"), "仍须恰好以 done 终止");
    }

    private AiServiceClient noopAiClient() {
        return new AiServiceClient() {
            public List<com.nevermiss.model.dto.AiExtractedItemResultDTO> analyzeGroupMessages(
                    com.nevermiss.model.dto.AiBatchRequestDTO r) { return List.of(); }
            public String generateDailySummary(com.nevermiss.model.dto.DailySummaryGenerateRequestDTO r) { return ""; }
            public com.nevermiss.model.vo.AssistantChatResponseVO chatAssistant(
                    AssistantChatRequestDTO r, Long a, List<Long> g) { return null; }
        };
    }

    private AssistantConversationService noopConversationService() {
        return new AssistantConversationService() {
            public PageDTO<AssistantConversationVO> listConversations(Long a, int c, int s) { return PageDTO.empty(1L, 20L); }
            public List<AssistantMessageVO> getConversationMessages(Long a, String c) { return List.of(); }
            public void renameConversation(Long a, String c, String t) { }
            public void deleteConversation(Long a, String c) { }
            public void recordExchange(Long a, String c, String t, String q, String ans, String cit,
                                       String reasoning, Integer ms) { }
        };
    }
}
