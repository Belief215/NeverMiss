package com.nevermiss.service.impl;

import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class AiHttpClientServiceImplTest {

    @Test
    void rejectsNonSuccessEnvelope() {
        AiHttpClientServiceImpl client = new AiHttpClientServiceImpl();

        assertThrows(IllegalStateException.class,
                () -> parse(client, "{\"code\":500,\"msg\":\"provider failed\"}"));
    }

    @Test
    void rejectsMissingDataInsteadOfTreatingItAsEmpty() {
        AiHttpClientServiceImpl client = new AiHttpClientServiceImpl();

        assertThrows(IllegalStateException.class,
                () -> parse(client, "{\"code\":200}"));
    }

    @Test
    void rejectsNonArrayData() {
        AiHttpClientServiceImpl client = new AiHttpClientServiceImpl();

        assertThrows(IllegalStateException.class,
                () -> parse(client, "{\"code\":200,\"data\":{}}"));
    }

    @Test
    void acceptsExplicitEmptyArray() {
        AiHttpClientServiceImpl client = new AiHttpClientServiceImpl();

        assertEquals(0, parse(client, "{\"code\":200,\"data\":[]}").size());
    }

    @Test
    void parsesValidatedItemFromSuccessEnvelope() {
        AiHttpClientServiceImpl client = new AiHttpClientServiceImpl();
        String json = "{\"code\":200,\"data\":[{"
                + "\"itemType\":\"TASK\",\"title\":\"接口联调\","
                + "\"content\":\"完成接口联调\",\"priority\":\"P1\","
                + "\"aiReasoning\":\"明确行动\",\"sourceMsgIds\":[\"msg-1\"],"
                + "\"importancePercentage\":80,\"action\":0,\"targetId\":null"
                + "}]}";

        List<AiExtractedItemResultDTO> items = parse(client, json);

        assertEquals(1, items.size());
        assertEquals("TASK", items.getFirst().getItemType());
        assertEquals(List.of("msg-1"), items.getFirst().getSourceMsgIds());
        assertEquals(0, items.getFirst().getFileCount());
    }

    @Test
    void rejectsNonSuccessEnvelopeForDailySummary() {
        AiHttpClientServiceImpl client = new AiHttpClientServiceImpl();

        assertThrows(IllegalStateException.class,
                () -> client.parseDailySummaryResponse("{\"code\":502,\"msg\":\"AI 每日总结暂不可用\"}"));
    }

    @Test
    void rejectsMissingDataForDailySummary() {
        AiHttpClientServiceImpl client = new AiHttpClientServiceImpl();

        assertThrows(IllegalStateException.class,
                () -> client.parseDailySummaryResponse("{\"code\":200}"));
    }

    @Test
    void parsesDailySummaryFromSuccessEnvelope() {
        AiHttpClientServiceImpl client = new AiHttpClientServiceImpl();
        String json = "{\"code\":200,\"msg\":\"success\",\"data\":{\"summaryText\":\"今日共处理 5 个群聊事项\"}}";

        String summaryText = client.parseDailySummaryResponse(json);

        assertEquals("今日共处理 5 个群聊事项", summaryText);
    }

    @SuppressWarnings("unchecked")
    private List<AiExtractedItemResultDTO> parse(AiHttpClientServiceImpl client, String response) {
        return (List<AiExtractedItemResultDTO>) ReflectionTestUtils.invokeMethod(
                client,
                "parsePythonResponse",
                response
        );
    }
}
