package com.nevermiss.model.dto.webhook;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import lombok.Data;

/**
 * 通用入站 Webhook 标准消息载荷。
 */
@Data
@JsonIgnoreProperties(ignoreUnknown = true)
public class WebhookInboundPayload {
    /** 必填：外部系统唯一消息 ID（用于幂等去重）。 */
    private String messageId;
    /** 文本消息内容（必填）。 */
    private String text;
    /** 可选：消息类型（当前仅支持 text；附件下载链路尚未成立，传入 image/file/folder 将返回 400）。 */
    private String messageType;
    /** 可选：发送者外部标识（默认 webhook_bot）。 */
    private String senderId;
    /** 可选：发送者展示名称（同步用于 AI 提取与上下文展示）。 */
    private String senderName;
    /** 可选：回复的父消息外部 ID。 */
    private String parentId;
    /** 可选：外部事件 ID。 */
    private String eventId;
    /** 可选：附件名称。 */
    private String fileName;
}
