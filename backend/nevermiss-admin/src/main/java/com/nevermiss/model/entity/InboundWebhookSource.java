package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.FieldFill;
import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableField;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import lombok.Data;
import lombok.ToString;

import java.time.LocalDateTime;

/**
 * 通用入站 Webhook 消息源配置实体（对应 {@code inbound_webhook_source}）。
 */
@Data
@ToString(exclude = {"activeSecret", "previousSecret"})
@TableName("inbound_webhook_source")
public class InboundWebhookSource {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    private Long accountId;

    private String tenantId;

    private Integer platformType;

    private String sourceKey;

    private String name;

    private Long groupId;

    private Long platformIdentityId;

    private String activeSecret;

    private String previousSecret;

    private LocalDateTime previousSecretExpiresAt;

    private Integer secretVersion;

    private LocalDateTime secretRotatedAt;

    /** 1-启用, 0-禁用 */
    private Integer status;

    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createdAt;

    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updatedAt;

    public boolean isEnabled() {
        return status != null && status == 1;
    }
}
