package com.nevermiss.service.ai;

import com.nevermiss.common.security.ServiceTokenFilter;
import com.nevermiss.model.dto.AiBatchRequestDTO;
import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import com.nevermiss.model.dto.DailySummaryGenerateRequestDTO;
import com.nevermiss.model.dto.assistant.AssistantChatMessageDTO;
import com.nevermiss.model.dto.assistant.AssistantChatRequestDTO;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class AiServiceHttpClientTest {

    private final AiServiceHttpClient client = new AiServiceHttpClient();

    @Test
    void parseGroupResponseRejectsNonSuccessEnvelope() {
        assertThrows(IllegalStateException.class,
                () -> client.parseGroupResponse("{\"code\":500,\"msg\":\"provider failed\"}"));
    }

    @Test
    void parseGroupResponseRejectsMissingData() {
        assertThrows(IllegalStateException.class,
                () -> client.parseGroupResponse("{\"code\":200}"));
    }

    @Test
    void parseGroupResponseRejectsNonArrayData() {
        assertThrows(IllegalStateException.class,
                () -> client.parseGroupResponse("{\"code\":200,\"data\":{}}"));
    }

    @Test
    void parseGroupResponseAcceptsEmptyArray() {
        assertEquals(0, client.parseGroupResponse("{\"code\":200,\"data\":[]}").size());
    }

    @Test
    void parseGroupResponseParsesValidatedItem() {
        String json = "{\"code\":200,\"data\":[{"
                + "\"itemType\":\"TASK\",\"title\":\"接口联调\","
                + "\"content\":\"完成接口联调\",\"priority\":\"P1\","
                + "\"aiReasoning\":\"明确行动\",\"sourceMsgIds\":[\"msg-1\"],"
                + "\"importancePercentage\":80,\"action\":0,\"targetId\":null"
                + "}]}";
        List<AiExtractedItemResultDTO> items = client.parseGroupResponse(json);
        assertEquals(1, items.size());
        assertEquals("TASK", items.getFirst().getItemType());
        assertEquals(List.of("msg-1"), items.getFirst().getSourceMsgIds());
        assertEquals(0, items.getFirst().getFileCount());
    }

    @Test
    void parseSummaryResponseRejectsNonSuccess() {
        assertThrows(IllegalStateException.class,
                () -> client.parseSummaryResponse("{\"code\":502,\"msg\":\"AI 每日总结暂不可用\"}"));
    }

    @Test
    void parseSummaryResponseRejectsMissingData() {
        assertThrows(IllegalStateException.class,
                () -> client.parseSummaryResponse("{\"code\":200}"));
    }

    @Test
    void parseSummaryResponseParsesSuccess() {
        String json = "{\"code\":200,\"msg\":\"success\",\"data\":{\"summaryText\":\"今日共处理 5 个群聊事项\"}}";
        assertEquals("今日共处理 5 个群聊事项", client.parseSummaryResponse(json));
    }

    @Test
    void parseAssistantResponseRejectsNonSuccessEnvelope() {
        assertThrows(IllegalStateException.class,
                () -> client.parseAssistantResponse("{\"code\":500,\"msg\":\"assistant failed\"}"));
    }

    @Test
    void parseAssistantResponseRejectsMissingData() {
        assertThrows(IllegalStateException.class,
                () -> client.parseAssistantResponse("{\"code\":200}"));
    }

    @Test
    void parseAssistantResponseMapsEventsAndCitations() {
        String json = "{\"code\":200,\"msg\":\"success\",\"data\":{"
                + "\"events\":["
                + "{\"type\":\"thinking\",\"text\":\"先理解问题\",\"durationMs\":1200},"
                + "{\"type\":\"tool_call\",\"tool\":\"query_tasks\",\"label\":\"查询任务\",\"status\":\"success\",\"summary\":\"找到 3 项\"},"
                + "{\"type\":\"text\",\"content\":\"今天有 3 项任务\"}"
                + "],"
                + "\"citations\":["
                + "{\"type\":\"task\",\"id\":\"123\",\"title\":\"完成 PR 评审\",\"source\":null},"
                + "{\"type\":\"file\",\"id\":\"456\",\"title\":\"设计稿.pdf\",\"source\":\"GROUP\"}"
                + "],"
                + "\"model\":\"deepseek-chat\",\"turns\":2}}";

        var response = client.parseAssistantResponse(json);

        assertEquals(3, response.getEvents().size());
        assertEquals("thinking", response.getEvents().get(0).getType());
        assertEquals(1200, response.getEvents().get(0).getDurationMs());
        assertEquals("query_tasks", response.getEvents().get(1).getTool());
        assertEquals("text", response.getEvents().get(2).getType());
        assertEquals(2, response.getCitations().size());
        assertEquals("task", response.getCitations().get(0).getType());
        assertNull(response.getCitations().get(0).getSource());
        assertEquals("file", response.getCitations().get(1).getType());
        assertEquals("GROUP", response.getCitations().get(1).getSource());
        assertEquals("deepseek-chat", response.getModel());
        assertEquals(2, response.getTurns());
    }

    @Test
    void parseAssistantResponseHandlesMissingDataObject() {
        var response = client.parseAssistantResponse("{\"code\":200,\"data\":null}");
        assertNotNull(response);
        assertEquals(0, response.getEvents().size());
    }

    @Test
    void parseAssistantResponseMapsDocumentProposalEvent() {
        String json = "{\"code\":200,\"msg\":\"success\",\"data\":{"
                + "\"events\":["
                + "{\"type\":\"document_proposal\",\"action\":\"create_document\","
                + "\"referenceFileId\":null,\"outputKind\":\"docx\",\"fileName\":\"周报.docx\","
                + "\"createContent\":{\"title\":\"本周周报\",\"sections\":[{\"body\":\"进展\"}]},"
                + "\"targetFormat\":null},"
                + "{\"type\":\"text\",\"content\":\"方案已就绪\"}"
                + "],\"citations\":[],\"model\":\"deepseek-chat\",\"turns\":2}}";

        var response = client.parseAssistantResponse(json);
        assertEquals(2, response.getEvents().size());
        var proposal = response.getEvents().get(0);
        assertEquals("document_proposal", proposal.getType());
        assertEquals("create_document", proposal.getAction());
        assertEquals("docx", proposal.getOutputKind());
        assertEquals("周报.docx", proposal.getFileName());
        assertNotNull(proposal.getCreateContent());
        assertEquals("本周周报", proposal.getCreateContent().get("title"));
        assertEquals("方案已就绪", response.getEvents().get(1).getContent());
    }

    @Test
    void outboundCallsAttachConfiguredServiceTokenAndRejectUnauthorized() throws Exception {
        List<String> receivedTokens = new ArrayList<>();
        HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/", exchange -> {
            String token = exchange.getRequestHeaders().getFirst(ServiceTokenFilter.HEADER);
            receivedTokens.add(token);
            if (!"test-shared-token".equals(token)) {
                byte[] err = "{\"code\":401,\"msg\":\"Unauthorized\"}".getBytes(StandardCharsets.UTF_8);
                exchange.sendResponseHeaders(401, err.length);
                try (OutputStream os = exchange.getResponseBody()) {
                    os.write(err);
                }
                return;
            }
            String path = exchange.getRequestURI().getPath();
            String bodyStr;
            if ("/api/analyze_group_messages".equals(path)) {
                bodyStr = "{\"code\":200,\"data\":[]}";
            } else if ("/api/generate_daily_summary".equals(path)) {
                bodyStr = "{\"code\":200,\"data\":{\"summaryText\":\"授权成功摘要\"}}";
            } else {
                bodyStr = "{\"code\":200,\"data\":{\"events\":[],\"citations\":[],\"model\":\"m\",\"turns\":1}}";
            }
            byte[] ok = bodyStr.getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().add("Content-Type", "application/json; charset=utf-8");
            exchange.sendResponseHeaders(200, ok.length);
            try (OutputStream os = exchange.getResponseBody()) {
                os.write(ok);
            }
        });
        server.start();
        try {
            String base = "http://127.0.0.1:" + server.getAddress().getPort();
            AiServiceHttpClient httpClient = new AiServiceHttpClient();
            ReflectionTestUtils.setField(httpClient, "analyzeGroupMessagesUrl", base + "/api/analyze_group_messages");
            ReflectionTestUtils.setField(httpClient, "dailySummaryUrl", base + "/api/generate_daily_summary");
            ReflectionTestUtils.setField(httpClient, "assistantChatUrl", base + "/api/assistant/chat");
            ReflectionTestUtils.setField(httpClient, "aiRequestTimeoutMs", 5000);
            ReflectionTestUtils.setField(httpClient, "serviceToken", "test-shared-token");

            AiBatchRequestDTO batchReq = new AiBatchRequestDTO();
            batchReq.setGroupId(1L);
            assertEquals(0, httpClient.analyzeGroupMessages(batchReq).size());

            DailySummaryGenerateRequestDTO summaryReq = new DailySummaryGenerateRequestDTO();
            summaryReq.setSummaryDate("2026-12-23");
            assertEquals("授权成功摘要", httpClient.generateDailySummary(summaryReq));

            AssistantChatRequestDTO chatReq = new AssistantChatRequestDTO();
            chatReq.setConversationId("c1");
            AssistantChatMessageDTO msg = new AssistantChatMessageDTO();
            msg.setRole("user");
            msg.setContent("hi");
            chatReq.setMessages(List.of(msg));
            assertEquals("m", httpClient.chatAssistant(chatReq, 1L, List.of(10L)).getModel());

            assertEquals(List.of("test-shared-token", "test-shared-token", "test-shared-token"), receivedTokens);

            // 未配置令牌时不得发送有效凭据，且上游 401 必须显式抛出鉴权失败异常。
            ReflectionTestUtils.setField(httpClient, "serviceToken", "");
            IllegalStateException ex = assertThrows(
                    IllegalStateException.class,
                    () -> httpClient.analyzeGroupMessages(batchReq)
            );
            assertTrue(ex.getMessage().contains("401"));
        } finally {
            server.stop(0);
        }
    }
}
