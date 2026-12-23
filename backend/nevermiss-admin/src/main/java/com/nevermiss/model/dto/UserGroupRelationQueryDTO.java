package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * <p>
 * 用户-群组关系查询数据传输对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "用户-群组关系查询参数")
public class UserGroupRelationQueryDTO {
    
    @Schema(description = "用户ID", example = "1234567890123456789")
    private Long userId;
    
    @Schema(description = "群组ID", example = "9876543210987654321")
    private Long groupId;
    
    @Schema(description = "监控状态：1-开启, 0-暂停", example = "1")
    private Integer isMonitoring;
    
    @Schema(description = "加入时间开始（查询范围）", example = "2026-03-01T00:00:00")
    private LocalDateTime joinTimeStart;
    
    @Schema(description = "加入时间结束（查询范围）", example = "2026-03-31T23:59:59")
    private LocalDateTime joinTimeEnd;
    
    @Schema(description = "页码（从1开始）", example = "1")
    private Integer pageNum = 1;
    
    @Schema(description = "每页大小", example = "20")
    private Integer pageSize = 20;
    
    @Schema(description = "排序字段：join_time, id", example = "join_time")
    private String orderBy = "join_time";
    
    @Schema(description = "排序方向：asc, desc", example = "desc")
    private String orderDirection = "desc";
    
    @Schema(description = "是否包含用户详情", example = "false")
    private Boolean includeUserDetails = false;
    
    @Schema(description = "是否包含群组详情", example = "false")
    private Boolean includeGroupDetails = false;
    
    // ========== 业务方法 ==========
    
    /**
     * 获取偏移量（用于分页查询）
     */
    public Integer getOffset() {
        if (pageNum == null || pageSize == null) {
            return 0;
        }
        return (pageNum - 1) * pageSize;
    }
    
    /**
     * 获取排序SQL
     */
    public String getOrderByClause() {
        if (orderBy == null || orderBy.trim().isEmpty()) {
            return "join_time DESC";
        }
        
        String safeOrderBy;
        switch (orderBy.toLowerCase()) {
            case "id":
                safeOrderBy = "id";
                break;
            case "join_time":
            default:
                safeOrderBy = "join_time";
                break;
        }
        
        String safeDirection = "desc".equalsIgnoreCase(orderDirection) ? "DESC" : "ASC";
        return safeOrderBy + " " + safeDirection;
    }
    
    /**
     * 验证查询参数
     */
    public boolean isValid() {
        // 至少有一个查询条件
        return userId != null || groupId != null || isMonitoring != null || 
               joinTimeStart != null || joinTimeEnd != null;
    }
    
    /**
     * 判断是否查询用户相关
     */
    public boolean isUserQuery() {
        return userId != null;
    }
    
    /**
     * 判断是否查询群组相关
     */
    public boolean isGroupQuery() {
        return groupId != null;
    }
    
    /**
     * 判断是否按监控状态查询
     */
    public boolean isMonitoringQuery() {
        return isMonitoring != null;
    }
    
    /**
     * 判断是否按时间范围查询
     */
    public boolean isTimeRangeQuery() {
        return joinTimeStart != null || joinTimeEnd != null;
    }
    
    /**
     * 获取查询描述（用于日志）
     */
    public String getQueryDescription() {
        StringBuilder sb = new StringBuilder();
        if (userId != null) {
            sb.append("用户ID:").append(userId).append(" ");
        }
        if (groupId != null) {
            sb.append("群组ID:").append(groupId).append(" ");
        }
        if (isMonitoring != null) {
            sb.append("监控状态:").append(isMonitoring == 1 ? "开启" : "暂停").append(" ");
        }
        if (joinTimeStart != null || joinTimeEnd != null) {
            sb.append("时间范围查询 ");
        }
        return sb.toString().trim();
    }
    
    /**
     * 构建查询条件SQL（WHERE子句）
     */
    public String buildWhereClause() {
        StringBuilder where = new StringBuilder("1=1");
        
        if (userId != null) {
            where.append(" AND user_id = #{userId}");
        }
        if (groupId != null) {
            where.append(" AND group_id = #{groupId}");
        }
        if (isMonitoring != null) {
            where.append(" AND is_monitoring = #{isMonitoring}");
        }
        if (joinTimeStart != null) {
            where.append(" AND join_time >= #{joinTimeStart}");
        }
        if (joinTimeEnd != null) {
            where.append(" AND join_time <= #{joinTimeEnd}");
        }
        
        return where.toString();
    }
}