package com.nevermiss.service.impl;

import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.Test;

import java.util.LinkedHashMap;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 飞书事件 JSON 解析单测（Jackson 替换 org.json 回归）。
 */
class FeishuMessageServiceImplTest {

    private final FeishuMessageServiceImpl service = new FeishuMessageServiceImpl();

    @Test
    void extractsBotAddedChatIdAndFailsWhenMissing() {
        assertEquals("oc_demo_chat_001", service.extractBotAddedChatId(Map.of("chatId", "oc_demo_chat_001")));
        assertThrows(IllegalArgumentException.class, () -> service.extractBotAddedChatId(Map.of()));
        assertThrows(IllegalArgumentException.class, () -> service.extractBotAddedChatId(Map.of("chatId", "")));
    }

    @Test
    void parsesTextAndMultimodalFieldsIntoStreamEntries() {
        Map<String, Object> message = new LinkedHashMap<>();
        message.put("messageId", "om_demo_001");
        message.put("chatId", "oc_demo_001");
        message.put("messageType", "file");
        message.put("parentId", "om_parent_001");
        message.put("content", "{\"text\":\"请查收附件\",\"image_key\":\"img_001\",\"file_key\":\"file_001\",\"file_name\":\"report.docx\"}");

        Map<String, Object> sender = Map.of(
                "tenantKey", "tenant_demo_001",
                "senderId", Map.of("openId", "ou_demo_001")
        );

        Map<String, String> entries = service.buildMessageStreamEntries(message, sender);

        assertEquals("tenant_demo_001", entries.get("tenant_id"));
        assertEquals("oc_demo_001", entries.get("chat_id"));
        assertEquals("tenant_demo_001:om_demo_001", entries.get("idempotency_key"));
        assertEquals("1", entries.get("platform_type"));
        assertEquals("om_demo_001", entries.get("message_id"));
        assertEquals("ou_demo_001", entries.get("sender_open_id"));
        assertEquals("file", entries.get("message_type"));
        assertEquals("om_parent_001", entries.get("parent_id"));
        assertEquals("请查收附件", entries.get("text"));
        assertEquals("img_001", entries.get("image_key"));
        assertEquals("file_001", entries.get("file_key"));
        assertEquals("report.docx", entries.get("file_name"));
        assertTrue(entries.get("raw_payload").contains("om_demo_001"));
    }

    @Test
    void parseContentFallsBackToEmptyObjectOnMalformedJson() {
        JsonNode malformed = service.parseContent("{not-valid-json");
        assertTrue(malformed.isObject());
        assertEquals(0, malformed.size());

        Map<String, Object> message = Map.of(
                "messageId", "om_demo_002",
                "chatId", "oc_demo_001",
                "content", "plain-non-json"
        );
        Map<String, Object> sender = Map.of(
                "tenantKey", "tenant_demo_001",
                "senderId", Map.of("openId", "ou_demo_001")
        );

        Map<String, String> entries = service.buildMessageStreamEntries(message, sender);
        assertEquals("text", entries.get("message_type"));
        assertFalse(entries.containsKey("text"));
        assertFalse(entries.containsKey("parent_id"));
    }

    @Test
    void rejectsMissingRequiredFields() {
        Map<String, Object> validMessage = Map.of("messageId", "om_1", "chatId", "oc_1");
        Map<String, Object> validSender = Map.of("tenantKey", "t_1", "senderId", Map.of("openId", "ou_1"));

        // 缺少 messageId
        assertThrows(IllegalArgumentException.class,
                () -> service.buildMessageStreamEntries(Map.of("chatId", "oc_1"), validSender));
        // 缺少 chatId
        assertThrows(IllegalArgumentException.class,
                () -> service.buildMessageStreamEntries(Map.of("messageId", "om_1"), validSender));
        // 缺少 tenantKey
        assertThrows(IllegalArgumentException.class,
                () -> service.buildMessageStreamEntries(validMessage, Map.of("senderId", Map.of("openId", "ou_1"))));
        // 缺少 senderId.openId
        assertThrows(IllegalArgumentException.class,
                () -> service.buildMessageStreamEntries(validMessage, Map.of("tenantKey", "t_1", "senderId", Map.of())));
    }
}
