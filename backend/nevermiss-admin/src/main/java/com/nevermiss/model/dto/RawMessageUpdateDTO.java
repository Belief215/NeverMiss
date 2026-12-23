package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import lombok.Data;

/**
 * <p>
 * 原始消息更新数据传输对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "原始消息更新参数")
public class RawMessageUpdateDTO {
    
    @Schema(description = "消息ID", required = true, example = "123456789")
    @NotNull(message = "消息ID不能为空")
    private Long id;
    
    @Schema(description = "租户ID", example = "tenant_001")
    @Size(max = 64, message = "租户ID长度不能超过64个字符")
    private String tenantId;
    
    @Schema(description = "所属群组ID", example = "123456789")
    private Long groupId;
    
    @Schema(description = "原始文本内容", example = "更新后的消息内容...")
    private String text;
    
    @Schema(description = "文本SHA256哈希值", example = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    @Size(max = 64, message = "文本哈希长度不能超过64个字符")
    private String textHash;
    
    @Schema(description = "父消息ID", example = "msg_123455")
    @Size(max = 128, message = "父消息ID长度不能超过128个字符")
    private String parentId;
    
    /**
     * 自动生成文本哈希（如果文本更新了）
     */
    public void generateTextHashIfNeeded() {
        if (text != null && (textHash == null || textHash.trim().isEmpty())) {
            // 这里可以调用工具类生成SHA256哈希
            // textHash = DigestUtils.sha256Hex(text);
        }
    }
    
    /**
     * 验证更新参数是否有效
     */
    public boolean hasUpdateFields() {
        return tenantId != null || groupId != null || text != null || 
               textHash != null || parentId != null;
    }
}