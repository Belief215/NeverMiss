package com.nevermiss.model.vo.webhook;

import com.fasterxml.jackson.databind.annotation.JsonSerialize;
import com.fasterxml.jackson.databind.ser.std.ToStringSerializer;
import lombok.Data;

@Data
public class WebhookInboundAckVO {
    private Boolean accepted;
    private String sourceKey;
    @JsonSerialize(using = ToStringSerializer.class)
    private Long groupId;
    private String messageId;
    private String idempotencyKey;
    private String streamId;
    /** 本次验签命中的密钥槽位：active 或 previous（宽限期旧密钥）。 */
    private String matchedKeySlot;
}
