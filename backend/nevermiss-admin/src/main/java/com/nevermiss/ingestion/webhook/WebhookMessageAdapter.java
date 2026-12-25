package com.nevermiss.ingestion.webhook;

import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.ingestion.InboundMessageAdapter;
import com.nevermiss.ingestion.NormalizedInboundMessage;
import com.nevermiss.model.dto.webhook.WebhookInboundPayload;
import com.nevermiss.model.entity.InboundWebhookSource;
import org.apache.commons.codec.digest.DigestUtils;
import org.springframework.stereotype.Component;

import java.util.Locale;
import java.util.Set;

/**
 * 通用入站 Webhook 消息适配器：将标准 Webhook JSON 载荷规范化为 {@link NormalizedInboundMessage}。
 *
 * <p>能力边界说明：通用 Webhook 入站当前仅支持 {@code text} 文本消息；
 * 外部附件二进制下载链路（需独立 SSRF 防护与签名上传通道）当前明确未成立/未开放，
 * 传入 {@code image}/{@code file}/{@code folder} 等类型将显式返回 400 拒绝，避免产生永不同步的孤立文件记录。
 */
@Component
public class WebhookMessageAdapter implements InboundMessageAdapter<WebhookMessageAdapter.WebhookEventContext> {

    private static final Set<String> SUPPORTED_TYPES = Set.of("text");

    public record WebhookEventContext(
            InboundWebhookSource source,
            WebhookInboundPayload payload,
            String rawPayloadJson
    ) {
    }

    @Override
    public PlatformType platformType() {
        return PlatformType.WEBHOOK;
    }

    @Override
    public NormalizedInboundMessage adapt(WebhookEventContext ctx) {
        if (ctx == null || ctx.source() == null || ctx.payload() == null) {
            throw new IllegalArgumentException("Webhook context, source and payload are required");
        }
        InboundWebhookSource source = ctx.source();
        WebhookInboundPayload payload = ctx.payload();

        String externalMsgId = requireNonBlank(payload.getMessageId(), "messageId");
        String messageType = (payload.getMessageType() == null || payload.getMessageType().isBlank())
                ? "text"
                : payload.getMessageType().trim().toLowerCase(Locale.ROOT);
        if (!SUPPORTED_TYPES.contains(messageType)) {
            throw new IllegalArgumentException(
                    "Webhook 当前仅支持 text 文本消息，附件自动下载链路尚未开放（unsupported messageType: " + messageType + "）"
            );
        }

        String text = payload.getText() == null ? null : payload.getText().trim();
        if ("text".equals(messageType) && (text == null || text.isBlank())) {
            throw new IllegalArgumentException("Field 'text' is required when messageType is text");
        }

        String externalChatId = "wh_" + source.getSourceKey();
        String normalizedMsgId = NormalizedInboundMessage.normalizeMessageId(
                PlatformType.WEBHOOK, source.getSourceKey(), externalMsgId);
        String idempotencyKey = NormalizedInboundMessage.buildIdempotencyKey(
                PlatformType.WEBHOOK, source.getTenantId(), externalChatId, externalMsgId);

        String rawSenderId = (payload.getSenderId() == null || payload.getSenderId().isBlank())
                ? "webhook_bot"
                : payload.getSenderId().trim();
        String senderOpenId = buildSenderOpenId(source.getSourceKey(), rawSenderId);

        String parentId = "";
        if (payload.getParentId() != null && !payload.getParentId().isBlank()) {
            parentId = NormalizedInboundMessage.normalizeMessageId(
                    PlatformType.WEBHOOK, source.getSourceKey(), payload.getParentId().trim());
        }

        return new NormalizedInboundMessage(
                PlatformType.WEBHOOK,
                source.getTenantId(),
                externalChatId,
                source.getGroupId(),
                normalizedMsgId,
                senderOpenId,
                messageType,
                text,
                null,
                null,
                payload.getFileName() == null ? null : payload.getFileName().trim(),
                parentId,
                payload.getEventId() == null ? "" : payload.getEventId().trim(),
                idempotencyKey,
                ctx.rawPayloadJson()
        );
    }

    public static String buildSenderOpenId(String sourceKey, String rawSenderId) {
        String safeSender = rawSenderId.replaceAll("[^a-zA-Z0-9._:-]", "_");
        String candidate = "wh:" + sourceKey + ":" + safeSender;
        if (candidate.length() <= 128) {
            return candidate;
        }
        return "wh:" + sourceKey + ":" + DigestUtils.sha256Hex(rawSenderId).substring(0, 32);
    }

    private static String requireNonBlank(String value, String field) {
        if (value == null || value.isBlank()) {
            throw new IllegalArgumentException("Missing required field: " + field);
        }
        return value.trim();
    }
}
