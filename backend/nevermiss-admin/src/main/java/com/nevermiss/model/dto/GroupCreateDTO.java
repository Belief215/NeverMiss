package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import  jakarta.validation.constraints.NotBlank;
import  jakarta.validation.constraints.NotNull;
import  jakarta.validation.constraints.Size;

/**
 * <p>
 * 群组创建数据传输对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-17
 */
@Data
@Schema(description = "群组创建参数")
public class GroupCreateDTO {
    
    @Schema(description = "租户ID", required = true, example = "tenant_001")
    @NotBlank(message = "租户ID不能为空")
    @Size(max = 64, message = "租户ID长度不能超过64个字符")
    private String tenantId;
    
    @Schema(description = "平台类型：1-飞书, 2-企业微信", required = true, example = "1")
    @NotNull(message = "平台类型不能为空")
    private Integer platformType;
    
    @Schema(description = "第三方平台的群聊唯一ID", required = true, example = "chat_123456")
    @NotBlank(message = "群聊ID不能为空")
    @Size(max = 128, message = "群聊ID长度不能超过128个字符")
    private String openChatId;
    
    @Schema(description = "群名称", required = true, example = "产品研发组")
    @NotBlank(message = "群名称不能为空")
    @Size(max = 128, message = "群名称长度不能超过128个字符")
    private String name;
    
    @Schema(description = "群成员总数", example = "50")
    private Integer memberCount = 0;
    
    @Schema(description = "群头像URL", example = "https://example.com/avatar.jpg")
    @Size(max = 512, message = "头像URL长度不能超过512个字符")
    private String avatarUrl;

    @Schema(description = "群主平台ID（飞书为 open_id）", example = "ou_xxx")
    @Size(max = 128, message = "群主ID长度不能超过128个字符")
    private String ownerId;

    @Schema(description = "群主显示名", example = "张三")
    @Size(max = 128, message = "群主名称长度不能超过128个字符")
    private String ownerName;
    
    @Schema(description = "状态：1-正常, 0-已解散", example = "1")
    private Integer status = 1;
}