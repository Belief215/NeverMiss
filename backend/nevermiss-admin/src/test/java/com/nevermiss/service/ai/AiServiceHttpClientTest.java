package com.nevermiss.service.ai;

import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;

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
                + "\"citations\":[{\"type\":\"task\",\"id\":\"123\",\"title\":\"完成 PR 评审\"}],"
                + "\"model\":\"deepseek-chat\",\"turns\":2}}";

        var response = client.parseAssistantResponse(json);

        assertEquals(3, response.getEvents().size());
        assertEquals("thinking", response.getEvents().get(0).getType());
        assertEquals(1200, response.getEvents().get(0).getDurationMs());
        assertEquals("query_tasks", response.getEvents().get(1).getTool());
        assertEquals("text", response.getEvents().get(2).getType());
        assertEquals(1, response.getCitations().size());
        assertEquals("task", response.getCitations().get(0).getType());
        assertEquals("deepseek-chat", response.getModel());
        assertEquals(2, response.getTurns());
    }

    @Test
    void parseAssistantResponseHandlesMissingDataObject() {
        var response = client.parseAssistantResponse("{\"code\":200,\"data\":null}");
        assertNotNull(response);
        assertEquals(0, response.getEvents().size());
    }
}
