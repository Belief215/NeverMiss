package com.nevermiss.model;

import cn.hutool.json.JSONUtil;
import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;

class AiExtractedItemResultDTOTest {

    @Test
    void mapsPythonSnakeCaseFieldsToJavaCamelCase() {
        String json = """
                [{
                  "item_type": "TASK",
                  "source_msg_ids": ["msg-1"],
                  "target_id": 101,
                  "action": 1
                }]
                """;

        List<AiExtractedItemResultDTO> results = JSONUtil.parseArray(json).toList(AiExtractedItemResultDTO.class);

        assertEquals("TASK", results.getFirst().getItemType());
        assertEquals(List.of("msg-1"), results.getFirst().getSourceMsgIds());
        assertEquals(101L, results.getFirst().getTargetId());
        assertEquals(1, results.getFirst().getAction());
    }
}
