package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.FieldFill;
import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableField;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import lombok.Data;

import java.time.LocalDateTime;

@Data
@TableName("raw_message")
public class RawMessage {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    private String tenantId;
    private Long groupId;
    private String idempotencyKey;
    private Integer platformType;
    private String eventId;
    private String messageId;
    private String parentId;
    private String senderOpenId;
    private String text;
    private String messageType;
    private String imageKey;
    private String fileKey;
    private String fileName;
    private String rawPayload;
    private String textHash;
    private Integer processed;

    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createdAt;

    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updatedAt;

    public boolean isReplyMessage() {
        return parentId != null && !parentId.trim().isEmpty();
    }

    public boolean isEmptyMessage() {
        return text == null || text.trim().isEmpty();
    }

    public boolean isResourceMessage() {
        return "image".equalsIgnoreCase(messageType)
                || "file".equalsIgnoreCase(messageType)
                || "folder".equalsIgnoreCase(messageType);
    }
}
