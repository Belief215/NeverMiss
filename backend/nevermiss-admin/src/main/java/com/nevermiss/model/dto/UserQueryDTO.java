package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * <p>
 * 用户查询数据传输对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "用户查询参数")
public class UserQueryDTO {
    
    @Schema(description = "租户ID", example = "tenant_001")
    private String tenantId;
    
    @Schema(description = "来源平台：1-飞书, 2-企业微信", example = "1")
    private Integer platformType;
    
    @Schema(description = "OpenID", example = "ou_123456")
    private String openId;
    
    @Schema(description = "UnionID", example = "union_123456")
    private String unionId;
    
    @Schema(description = "用户昵称（模糊查询）", example = "张三")
    private String nickname;
    
    @Schema(description = "企业邮箱", example = "zhangsan@company.com")
    private String email;
    
    @Schema(description = "手机号", example = "13800138000")
    private String mobile;
    
    @Schema(description = "状态：1-正常, 0-禁用, 2-非激活", example = "1")
    private Integer status;
    
    @Schema(description = "创建时间开始")
    private LocalDateTime createdAtStart;
    
    @Schema(description = "创建时间结束")
    private LocalDateTime createdAtEnd;
    
    @Schema(description = "页码", example = "1")
    private Integer pageNum = 1;
    
    @Schema(description = "每页大小", example = "20")
    private Integer pageSize = 20;
    
    @Schema(description = "排序字段：id, created_at, updated_at", example = "created_at")
    private String orderBy = "created_at";
    
    @Schema(description = "排序方向：asc, desc", example = "desc")
    private String orderDirection = "desc";
    
    @Schema(description = "是否包含禁用用户", example = "false")
    private Boolean includeDisabled = false;
    
    @Schema(description = "是否只查询有邮箱的用户", example = "false")
    private Boolean hasEmailOnly = false;
    
    @Schema(description = "是否只查询有手机号的用户", example = "false")
    private Boolean hasMobileOnly = false;
    
    // ========== 业务方法 ==========
    
    /**
     * 验证查询参数
     */
    public boolean isValid() {
        // 必须至少有一个查询条件
        return tenantId != null || platformType != null || openId != null || 
               unionId != null || nickname != null || email != null || 
               mobile != null || status != null || 
               createdAtStart != null || createdAtEnd != null;
    }
    
    /**
     * 获取偏移量
     */
    public int getOffset() {
        return (pageNum - 1) * pageSize;
    }
    
    /**
     * 构建排序字符串
     */
    public String getOrderByClause() {
        if (orderBy == null || orderBy.trim().isEmpty()) {
            return "created_at DESC";
        }
        return orderBy + " " + orderDirection.toUpperCase();
    }
    
    /**
     * 获取状态过滤条件
     */
    public Integer getStatusFilter() {
        if (includeDisabled != null && includeDisabled) {
            return null; // 不过滤状态
        }
        return status != null ? status : 1; // 默认只查询正常用户
    }
}
