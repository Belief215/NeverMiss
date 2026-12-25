package com.nevermiss.ingestion;

import com.nevermiss.model.dto.RawMessageCreateDTO;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.service.GroupService;
import org.apache.commons.codec.digest.DigestUtils;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.stereotype.Component;

/**
 * 统一入站消息处理器（L1 低价值过滤 + 群组归属解析 + 幂等落库 `raw_message`）。
 *
 * <p>被统一队列消费者 {@code InboundMessageConsumer} 与历史飞书流兼容排空器共同复用。
 */
@Component
public class InboundMessageProcessor {

    public enum Outcome {
        SAVED,
        FILTERED_LOW_VALUE,
        DUPLICATE
    }

    private final SysGroupMapper sysGroupMapper;
    private final GroupService groupService;

    public InboundMessageProcessor(SysGroupMapper sysGroupMapper, GroupService groupService) {
        this.sysGroupMapper = sysGroupMapper;
        this.groupService = groupService;
    }

    public Outcome process(NormalizedInboundMessage message) {
        if (message == null) {
            throw new IllegalArgumentException("NormalizedInboundMessage must not be null");
        }
        String messageType = (message.messageType() == null || message.messageType().isBlank())
                ? "text"
                : message.messageType();
        if (isLowValueText(messageType, message.text())) {
            return Outcome.FILTERED_LOW_VALUE;
        }

        Long groupId = message.resolvedGroupId();
        if (groupId == null) {
            groupId = sysGroupMapper.selectGroupIdByChatId(
                    String.valueOf(message.platformType().getCode()),
                    message.externalChatId()
            );
        }
        if (groupId == null) {
            throw new IllegalStateException("Unregistered group for platform="
                    + message.platformType().getSlug() + ", chatId=" + message.externalChatId());
        }

        RawMessageCreateDTO dto = new RawMessageCreateDTO();
        dto.setMessageId(message.messageId());
        dto.setGroupId(groupId);
        dto.setText(message.text());
        dto.setMessageType(messageType);
        dto.setImageKey(message.imageKey());
        dto.setFileKey(message.fileKey());
        dto.setFileName(message.fileName());
        dto.setSenderOpenId(message.senderOpenId());
        dto.setTenantId(message.tenantId());
        dto.setPlatformType(message.platformType().getCode());
        dto.setIdempotencyKey(message.idempotencyKey());
        dto.setParentId(message.parentId() == null ? "" : message.parentId());
        dto.setEventId(message.eventId() == null ? "" : message.eventId());
        dto.setRawPayload(message.rawPayload());
        if (message.text() != null && !message.text().isBlank()) {
            dto.setTextHash(DigestUtils.sha256Hex(message.text()));
        }

        try {
            groupService.saveMessage(dto);
            return Outcome.SAVED;
        } catch (DuplicateKeyException duplicate) {
            return Outcome.DUPLICATE;
        }
    }

    /**
     * L1 文本清洗：非纯文本资产一律放行；长度 < 2 或无信息量确认词过滤。
     */
    boolean isLowValueText(String messageType, String text) {
        if (!"text".equalsIgnoreCase(messageType)) {
            return false;
        }
        if (text == null || text.trim().length() < 2) {
            return true;
        }
        String normalized = text.trim();
        return "收到".equals(normalized) || "好的".equals(normalized) || "ok".equalsIgnoreCase(normalized);
    }
}
