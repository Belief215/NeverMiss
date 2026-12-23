package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import lombok.Data;

@Data
@Schema(description = "原始消息创建参数")
public class RawMessageCreateDTO {

    @Schema(description = "租户ID", required = true, example = "tenant_001")
    @NotBlank(message = "租户ID不能为空")
    @Size(max = 64, message = "租户ID长度不能超过64个字符")
    private String tenantId;

    @Schema(description = "所属群组ID", required = true, example = "123456789")
    @NotNull(message = "群组ID不能为空")
    private Long groupId;

    @Schema(description = "幂等键", required = true, example = "tenant_001:event_123456")
    @NotBlank(message = "幂等键不能为空")
    @Size(max = 128, message = "幂等键长度不能超过128个字符")
    private String idempotencyKey;

    @Schema(description = "平台类型", required = true, example = "1")
    @NotNull(message = "平台类型不能为空")
    private Integer platformType;

    @Schema(description = "事件ID", example = "event_123456")
    @Size(max = 128, message = "事件ID长度不能超过128个字符")
    private String eventId;

    @Schema(description = "消息ID", required = true, example = "msg_123456")
    @NotBlank(message = "消息ID不能为空")
    @Size(max = 128, message = "消息ID长度不能超过128个字符")
    private String messageId;

    @Schema(description = "父消息ID", example = "msg_123455")
    @Size(max = 128, message = "父消息ID长度不能超过128个字符")
    private String parentId;

    @Schema(description = "发送人标识", required = true, example = "user_123456")
    @NotBlank(message = "发送人标识不能为空")
    @Size(max = 128, message = "发送人标识长度不能超过128个字符")
    private String senderOpenId;

    @Schema(description = "原始文本内容", example = "今天下班前完成对账")
    private String text;

    @Schema(description = "消息类型", example = "text")
    @Size(max = 32, message = "消息类型长度不能超过32个字符")
    private String messageType;

    @Schema(description = "飞书图片资源标识", example = "img_v3_xxx")
    @Size(max = 255, message = "图片资源标识长度不能超过255个字符")
    private String imageKey;

    @Schema(description = "飞书文件资源标识", example = "file_v3_xxx")
    @Size(max = 255, message = "文件资源标识长度不能超过255个字符")
    private String fileKey;

    @Schema(description = "文件名称", example = "Q2需求文档.docx")
    @Size(max = 255, message = "文件名称长度不能超过255个字符")
    private String fileName;

    @Schema(description = "飞书原始消息体")
    private String rawPayload;

    @Schema(description = "文本SHA256哈希", example = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    @Size(max = 64, message = "文本哈希长度不能超过64个字符")
    private String textHash;

    public void generateTextHashIfNeeded() {
        if ((textHash == null || textHash.trim().isEmpty())
                && text != null && !text.trim().isEmpty()) {
            // 留给调用方按需生成 hash
        }
    }

    public void generateIdempotencyKeyIfNeeded() {
        if ((idempotencyKey == null || idempotencyKey.trim().isEmpty())
                && tenantId != null && messageId != null) {
            idempotencyKey = tenantId + ":" + messageId;
        }
    }
}
