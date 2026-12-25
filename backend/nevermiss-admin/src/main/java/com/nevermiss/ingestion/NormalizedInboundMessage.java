package com.nevermiss.ingestion;

import com.nevermiss.common.enums.PlatformType;
import org.apache.commons.codec.digest.DigestUtils;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * 统一规范化入站消息模型（所有消息源地基契约）。
 *
 * <p>通用 Webhook 入口与飞书等第三方平台适配器均把各自载荷规范化为本模型，
 * 随后投递到同一条入站网关、L1 过滤与幂等落库流水线。
 */
public record NormalizedInboundMessage(
        PlatformType platformType,
        String tenantId,
        String externalChatId,
        Long resolvedGroupId,
        String messageId,
        String senderOpenId,
        String messageType,
        String text,
        String imageKey,
        String fileKey,
        String fileName,
        String parentId,
        String eventId,
        String idempotencyKey,
        String rawPayload
) {

    public static final String FIELD_PLATFORM_TYPE = "platform_type";
    public static final String FIELD_TENANT_ID = "tenant_id";
    public static final String FIELD_CHAT_ID = "chat_id";
    public static final String FIELD_GROUP_ID = "group_id";
    public static final String FIELD_MESSAGE_ID = "message_id";
    public static final String FIELD_SENDER_OPEN_ID = "sender_open_id";
    public static final String FIELD_MESSAGE_TYPE = "message_type";
    public static final String FIELD_TEXT = "text";
    public static final String FIELD_IMAGE_KEY = "image_key";
    public static final String FIELD_FILE_KEY = "file_key";
    public static final String FIELD_FILE_NAME = "file_name";
    public static final String FIELD_PARENT_ID = "parent_id";
    public static final String FIELD_EVENT_ID = "event_id";
    public static final String FIELD_IDEMPOTENCY_KEY = "idempotency_key";
    public static final String FIELD_RAW_PAYLOAD = "raw_payload";

    /**
     * 计算跨平台无碰撞的幂等键。
     *
     * <p>飞书沿用历史格式 {@code tenantId:messageId} 以保持存量去重兼容；
     * 通用 Webhook 与其余新源采用 {@code slug:tenantId:chatId:messageId}，
     * 防止不同渠道的短自增 ID 跨群或跨平台撞唯一键。
     */
    public static String buildIdempotencyKey(
            PlatformType platformType,
            String tenantId,
            String externalChatId,
            String externalMessageId
    ) {
        if (platformType == PlatformType.FEISHU) {
            return tenantId + ":" + externalMessageId;
        }
        String raw = platformType.getSlug() + ":" + tenantId + ":" + externalChatId + ":" + externalMessageId;
        if (raw.length() <= 128) {
            return raw;
        }
        return platformType.getSlug() + ":" + DigestUtils.sha256Hex(raw);
    }

    /**
     * 规范化落库的 {@code raw_message.message_id}，防止跨平台/跨群碰撞。
     *
     * <p>飞书原生 {@code om_*} 全局唯一且被文件下载接口直接引用，保持原值；
     * 通用 Webhook 统一加来源命名空间前缀 {@code wh:{sourceKey}:{externalMessageId}}。
     */
    public static String normalizeMessageId(
            PlatformType platformType,
            String sourceNamespace,
            String externalMessageId
    ) {
        if (platformType == PlatformType.FEISHU) {
            return externalMessageId;
        }
        String candidate = "wh:" + sourceNamespace + ":" + externalMessageId;
        if (candidate.length() <= 128) {
            return candidate;
        }
        return "wh:" + sourceNamespace + ":" + DigestUtils.sha256Hex(externalMessageId).substring(0, 32);
    }

    /**
     * 序列化为 Redis Stream 字段 Map（空值不写入以节约内存）。
     */
    public Map<String, String> toStreamEntries() {
        Map<String, String> entries = new LinkedHashMap<>();
        entries.put(FIELD_TENANT_ID, tenantId);
        entries.put(FIELD_CHAT_ID, externalChatId);
        if (resolvedGroupId != null) {
            entries.put(FIELD_GROUP_ID, String.valueOf(resolvedGroupId));
        }
        entries.put(FIELD_IDEMPOTENCY_KEY, idempotencyKey);
        entries.put(FIELD_PLATFORM_TYPE, String.valueOf(platformType.getCode()));
        entries.put(FIELD_MESSAGE_ID, messageId);
        entries.put(FIELD_SENDER_OPEN_ID, senderOpenId);
        entries.put(FIELD_MESSAGE_TYPE, (messageType == null || messageType.isBlank()) ? "text" : messageType);
        if (rawPayload != null && !rawPayload.isBlank()) {
            entries.put(FIELD_RAW_PAYLOAD, rawPayload);
        }
        if (text != null && !text.isBlank()) {
            entries.put(FIELD_TEXT, text);
        }
        if (imageKey != null && !imageKey.isBlank()) {
            entries.put(FIELD_IMAGE_KEY, imageKey);
        }
        if (fileKey != null && !fileKey.isBlank()) {
            entries.put(FIELD_FILE_KEY, fileKey);
        }
        if (fileName != null && !fileName.isBlank()) {
            entries.put(FIELD_FILE_NAME, fileName);
        }
        if (parentId != null && !parentId.isBlank()) {
            entries.put(FIELD_PARENT_ID, parentId);
        }
        if (eventId != null && !eventId.isBlank()) {
            entries.put(FIELD_EVENT_ID, eventId);
        }
        return entries;
    }

    /**
     * 从 Redis Stream 字段 Map 反序列化，兼容飞书旧格式与统一新格式。
     */
    public static NormalizedInboundMessage fromStreamEntries(Map<String, String> fieldMap) {
        if (fieldMap == null || fieldMap.isEmpty()) {
            throw new IllegalArgumentException("Empty inbound stream entries");
        }
        int code = Integer.parseInt(requireEntry(fieldMap, FIELD_PLATFORM_TYPE));
        PlatformType platformType = PlatformType.fromCode(code);
        if (platformType == null) {
            throw new IllegalArgumentException("Unsupported platform_type in stream: " + code);
        }
        Long resolvedGroupId = null;
        String groupIdStr = fieldMap.get(FIELD_GROUP_ID);
        if (groupIdStr != null && !groupIdStr.isBlank()) {
            resolvedGroupId = Long.valueOf(groupIdStr.trim());
        }
        return new NormalizedInboundMessage(
                platformType,
                requireEntry(fieldMap, FIELD_TENANT_ID),
                fieldMap.getOrDefault(FIELD_CHAT_ID, ""),
                resolvedGroupId,
                requireEntry(fieldMap, FIELD_MESSAGE_ID),
                requireEntry(fieldMap, FIELD_SENDER_OPEN_ID),
                fieldMap.getOrDefault(FIELD_MESSAGE_TYPE, "text"),
                fieldMap.get(FIELD_TEXT),
                fieldMap.get(FIELD_IMAGE_KEY),
                fieldMap.get(FIELD_FILE_KEY),
                fieldMap.get(FIELD_FILE_NAME),
                fieldMap.getOrDefault(FIELD_PARENT_ID, ""),
                fieldMap.getOrDefault(FIELD_EVENT_ID, ""),
                requireEntry(fieldMap, FIELD_IDEMPOTENCY_KEY),
                fieldMap.get(FIELD_RAW_PAYLOAD)
        );
    }

    private static String requireEntry(Map<String, String> map, String key) {
        String value = map.get(key);
        if (value == null || value.isBlank()) {
            throw new IllegalArgumentException("Missing required stream field: " + key);
        }
        return value;
    }
}
