package com.nevermiss.service.impl;

import com.fasterxml.jackson.databind.JsonNode;
import com.lark.oapi.core.utils.Jsons;
import com.lark.oapi.service.im.v1.model.EventMessage;
import com.lark.oapi.service.im.v1.model.EventSender;
import com.lark.oapi.service.im.v1.model.I18nNames;
import com.lark.oapi.service.im.v1.model.MentionEvent;
import com.lark.oapi.service.im.v1.model.P2ChatMemberBotAddedV1Data;
import com.lark.oapi.service.im.v1.model.P2MessageReceiveV1Data;
import com.lark.oapi.service.im.v1.model.UserId;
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

    @Test
    void serializesRealLarkSdkBotAddedBeanViaJackson() {
        String rawLarkEventJson = """
                {
                  "chat_id": "oc_lark_real_001",
                  "name": "测试群",
                  "external": false,
                  "operator_tenant_key": "tenant_lark_001",
                  "operator_id": {
                    "open_id": "ou_operator_001",
                    "union_id": "on_operator_001",
                    "user_id": "u_operator_001"
                  },
                  "i18n_names": {
                    "zh_cn": "测试群",
                    "en_us": "Test Group"
                  }
                }
                """;
        P2ChatMemberBotAddedV1Data bean = Jsons.DEFAULT.fromJson(rawLarkEventJson, P2ChatMemberBotAddedV1Data.class);
        assertEquals("oc_lark_real_001", service.extractBotAddedChatId(bean));

        // Direct JavaBean construction with nested I18nNames & UserId
        P2ChatMemberBotAddedV1Data built = new P2ChatMemberBotAddedV1Data();
        built.setChatId("oc_lark_built_002");
        built.setI18nNames(I18nNames.newBuilder().zhCn("研发群").enUs("Eng").build());
        built.setOperatorId(UserId.newBuilder().openId("ou_op_2").build());
        assertEquals("oc_lark_built_002", service.extractBotAddedChatId(built));
    }

    @Test
    void serializesRealLarkSdkMessageAndSenderBeansViaJackson() {
        String rawLarkEventJson = """
                {
                  "sender": {
                    "sender_id": {
                      "union_id": "on_real_sender_001",
                      "user_id": "u_real_sender_001",
                      "open_id": "ou_real_sender_001"
                    },
                    "sender_type": "user",
                    "tenant_key": "tenant_real_001"
                  },
                  "message": {
                    "message_id": "om_real_msg_001",
                    "root_id": "om_root_001",
                    "parent_id": "om_parent_001",
                    "create_time": "1734930000000",
                    "chat_id": "oc_real_chat_001",
                    "chat_type": "group",
                    "message_type": "text",
                    "content": "{\\"text\\":\\"@_user_1 明晚8点前提交周报\\"}",
                    "mentions": [
                      {
                        "key": "@_user_1",
                        "id": {
                          "open_id": "ou_mentioned_001",
                          "union_id": "on_mentioned_001",
                          "user_id": "u_mentioned_001"
                        },
                        "name": "演示成员",
                        "tenant_key": "tenant_real_001"
                      }
                    ]
                  }
                }
                """;
        P2MessageReceiveV1Data data = Jsons.DEFAULT.fromJson(rawLarkEventJson, P2MessageReceiveV1Data.class);
        EventMessage message = data.getMessage();
        EventSender sender = data.getSender();

        Map<String, String> entries = service.buildMessageStreamEntries(message, sender);

        assertEquals("tenant_real_001", entries.get("tenant_id"));
        assertEquals("oc_real_chat_001", entries.get("chat_id"));
        assertEquals("tenant_real_001:om_real_msg_001", entries.get("idempotency_key"));
        assertEquals("1", entries.get("platform_type"));
        assertEquals("om_real_msg_001", entries.get("message_id"));
        assertEquals("ou_real_sender_001", entries.get("sender_open_id"));
        assertEquals("text", entries.get("message_type"));
        assertEquals("om_parent_001", entries.get("parent_id"));
        assertEquals("@_user_1 明晚8点前提交周报", entries.get("text"));
        assertTrue(entries.get("raw_payload").contains("om_real_msg_001"));
        assertTrue(entries.get("raw_payload").contains("ou_mentioned_001"));

        // Direct Lark Builder construction with null optional fields (parentId/mentions null)
        EventMessage minimalMsg = EventMessage.newBuilder()
                .messageId("om_real_msg_002")
                .chatId("oc_real_chat_001")
                .messageType("text")
                .content("{\"text\":\"周五下午三点评审\"}")
                .mentions(new MentionEvent[]{
                        MentionEvent.newBuilder()
                                .key("@_user_1")
                                .id(UserId.newBuilder().openId("ou_m2").build())
                                .name("测试人")
                                .build()
                })
                .build();
        EventSender minimalSender = EventSender.newBuilder()
                .tenantKey("tenant_real_001")
                .senderId(UserId.newBuilder().openId("ou_real_sender_002").build())
                .build();
        Map<String, String> minimalEntries = service.buildMessageStreamEntries(minimalMsg, minimalSender);
        assertEquals("om_real_msg_002", minimalEntries.get("message_id"));
        assertEquals("周五下午三点评审", minimalEntries.get("text"));
        assertFalse(minimalEntries.containsKey("parent_id"));
    }
}
