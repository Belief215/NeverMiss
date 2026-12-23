package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import  jakarta.validation.constraints.Size;

/**
 * <p>
 * 群组更新数据传输对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-17
 */
@Data
@Schema(description = "群组更新参数")
public class GroupUpdateDTO {
    
    @Schema(description = "群名称", example = "产品研发组-更新")
    @Size(max = 128, message = "群名称长度不能超过128个字符")
    private String name;
    
    @Schema(description = "群成员总数", example = "60")
    private Integer memberCount;
    
    @Schema(description = "群头像URL", example = "https://example.com/new-avatar.jpg")
    @Size(max = 512, message = "头像URL长度不能超过512个字符")
    private String avatarUrl;
    
    @Schema(description = "状态：1-正常, 0-已解散", example = "1")
    private Integer status;
    
    // 注意：tenantId、platformType、openChatId通常不允许修改
    // 这些是业务标识字段
}