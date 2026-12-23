package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import  jakarta.validation.constraints.Min;
import  jakarta.validation.constraints.NotNull;

/**
 * <p>
 * 群组查询数据传输对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-17
 */
@Data
@Schema(description = "群组查询参数")
public class GroupQueryDTO {
    
    @Schema(description = "租户ID", required = true, example = "tenant_001")
    @NotNull(message = "租户ID不能为空")
    private String tenantId;
    
    @Schema(description = "平台类型：1-飞书, 2-企业微信", example = "1")
    private Integer platformType;
    
    @Schema(description = "群组名称（模糊查询）", example = "产品")
    private String name;
    
    @Schema(description = "状态：1-正常, 0-已解散", example = "1")
    private Integer status;
    
    @Schema(description = "最小成员数量", example = "10")
    @Min(value = 0, message = "最小成员数量不能小于0")
    private Integer minMemberCount;
    
    @Schema(description = "最大成员数量", example = "100")
    @Min(value = 0, message = "最大成员数量不能小于0")
    private Integer maxMemberCount;
    
    @Schema(description = "页码，从1开始", example = "1")
    @Min(value = 1, message = "页码必须大于0")
    private Integer page = 1;
    
    @Schema(description = "每页大小", example = "10")
    @Min(value = 1, message = "每页大小必须大于0")
    private Integer size = 10;
    
    @Schema(description = "排序字段：createdAt, memberCount, name", example = "createdAt")
    private String orderBy = "createdAt";
    
    @Schema(description = "排序方向：asc, desc", example = "desc")
    private String orderDirection = "desc";
}