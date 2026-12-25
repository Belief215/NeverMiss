package com.nevermiss.model.vo.webhook;

import com.fasterxml.jackson.databind.annotation.JsonSerialize;
import com.fasterxml.jackson.databind.ser.std.ToStringSerializer;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * Webhook 来源列表展示 VO（永不返回明文密钥，仅返回脱敏摘要）。
 */
@Data
public class WebhookSourceVO {
    @JsonSerialize(using = ToStringSerializer.class)
    private Long id;
    private String sourceKey;
    private String endpointPath;
    private String name;
    private String tenantId;
    @JsonSerialize(using = ToStringSerializer.class)
    private Long groupId;
    @JsonSerialize(using = ToStringSerializer.class)
    private Long platformIdentityId;
    private Integer platformType;
    private String platformTypeDesc;
    private String secretPreview;
    private Integer secretVersion;
    private LocalDateTime secretRotatedAt;
    private LocalDateTime previousSecretExpiresAt;
    private Boolean enabled;
    private LocalDateTime createdAt;
}
