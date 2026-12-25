package com.nevermiss.ingestion.feishu;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.ingestion.InboundMessageAdapter;
import com.nevermiss.ingestion.NormalizedInboundMessage;
import org.springframework.stereotype.Component;

/**
 * 飞书消息适配器：将飞书消息与发送者载荷规范化为统一 {@link NormalizedInboundMessage}。
 */
@Component
public class FeishuMessageAdapter implements InboundMessageAdapter<FeishuMessageAdapter.FeishuRawEvent> {

    private static final ObjectMapper OBJECT_MAPPER = new ObjectMapper();

    public record FeishuRawEvent(Object messagePayload, Object senderPayload) {
    }

    @Override
    public PlatformType platformType() {
        return PlatformType.FEISHU;
    }

    @Override
    public NormalizedInboundMessage adapt(FeishuRawEvent rawEvent) {
        if (rawEvent == null) {
            throw new IllegalArgumentException("Feishu raw event must not be null");
        }
        return adapt(rawEvent.messagePayload(), rawEvent.senderPayload());
    }

    public NormalizedInboundMessage adapt(Object messagePayload, Object senderPayload) {
        JsonNode messageJson = OBJECT_MAPPER.valueToTree(messagePayload);
        JsonNode senderJson = OBJECT_MAPPER.valueToTree(senderPayload);
        String rawContent = optText(messageJson, "content", "{}");
        JsonNode contentJson = parseContent(rawContent);

        String messageId = requireText(messageJson, "messageId");
        String tenantId = requireText(senderJson, "tenantKey");
        String senderOpenId = requireText(requireObject(senderJson, "senderId"), "openId");
        String chatId = requireText(messageJson, "chatId");
        String messageType = optText(messageJson, "messageType", "text");
        String parentId = optText(messageJson, "parentId", "");

        String text = optText(contentJson, "text", null);
        String imageKey = optText(contentJson, "image_key", null);
        String fileKey = optText(contentJson, "file_key", null);
        String fileName = optText(contentJson, "file_name", null);

        String idempotencyKey = NormalizedInboundMessage.buildIdempotencyKey(
                PlatformType.FEISHU, tenantId, chatId, messageId);
        String normalizedMsgId = NormalizedInboundMessage.normalizeMessageId(
                PlatformType.FEISHU, chatId, messageId);

        return new NormalizedInboundMessage(
                PlatformType.FEISHU,
                tenantId,
                chatId,
                null,
                normalizedMsgId,
                senderOpenId,
                messageType,
                text,
                imageKey,
                fileKey,
                fileName,
                parentId,
                "",
                idempotencyKey,
                messageJson.toString()
        );
    }

    public String extractBotAddedChatId(Object eventPayload) {
        JsonNode eventNode = OBJECT_MAPPER.valueToTree(eventPayload);
        return requireText(eventNode, "chatId");
    }

    public JsonNode parseContent(String content) {
        if (content == null || content.isBlank()) {
            return OBJECT_MAPPER.createObjectNode();
        }
        try {
            JsonNode node = OBJECT_MAPPER.readTree(content);
            return (node != null && node.isObject()) ? node : OBJECT_MAPPER.createObjectNode();
        } catch (Exception ignored) {
            return OBJECT_MAPPER.createObjectNode();
        }
    }

    private static String requireText(JsonNode node, String field) {
        if (node == null || !node.hasNonNull(field)) {
            throw new IllegalArgumentException("Missing required field: " + field);
        }
        String value = node.get(field).asText();
        if (value == null || value.isEmpty()) {
            throw new IllegalArgumentException("Empty required field: " + field);
        }
        return value;
    }

    private static JsonNode requireObject(JsonNode node, String field) {
        if (node == null || !node.hasNonNull(field) || !node.get(field).isObject()) {
            throw new IllegalArgumentException("Missing required object field: " + field);
        }
        return node.get(field);
    }

    private static String optText(JsonNode node, String field, String defaultValue) {
        if (node == null || !node.hasNonNull(field)) {
            return defaultValue;
        }
        return node.get(field).asText(defaultValue);
    }
}
