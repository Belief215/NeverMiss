package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * <p>
 * 原始消息查询数据传输对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "原始消息查询参数")
public class RawMessageQueryDTO {
    
    @Schema(description = "租户ID", example = "tenant_001")
    private String tenantId;
    
    @Schema(description = "所属群组ID", example = "123456789")
    private Long groupId;
    
    @Schema(description = "平台类型：1-飞书, 2-企业微信", example = "1")
    private Integer platformType;
    
    @Schema(description = "消息ID", example = "msg_123456")
    private String messageId;
    
    @Schema(description = "父消息ID", example = "msg_123455")
    private String parentId;
    
    @Schema(description = "发送人标识", example = "user_123456")
    private String senderOpenId;
    
    @Schema(description = "消息内容关键词（模糊查询）", example = "会议")
    private String keyword;
    
    @Schema(description = "是否只查询回复消息", example = "false")
    private Boolean replyOnly = false;
    
    @Schema(description = "是否只查询非空消息", example = "true")
    private Boolean nonEmptyOnly = true;
    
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
    
    // ========== 业务方法 ==========
    
    /**
     * 验证查询参数
     */
    public boolean isValid() {
        // 必须至少有一个查询条件
        return tenantId != null || groupId != null || messageId != null || 
               senderOpenId != null || keyword != null || 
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
}