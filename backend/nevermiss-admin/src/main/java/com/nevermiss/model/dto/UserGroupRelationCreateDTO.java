package com.nevermiss.model.dto;

import com.nevermiss.model.entity.SysUserGroupRelation;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import lombok.Data;

/**
 * <p>
 * 用户-群组关系创建数据传输对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "用户-群组关系创建参数")
public class UserGroupRelationCreateDTO {
    
    @Schema(description = "用户ID", required = true, example = "1234567890123456789")
    @NotNull(message = "用户ID不能为空")
    private Long userId;
    
    @Schema(description = "群组ID", required = true, example = "9876543210987654321")
    @NotNull(message = "群组ID不能为空")
    private Long groupId;
    
    @Schema(description = "个人的AI监控状态：1-开启监控, 0-暂停监控", example = "1")
    private Integer isMonitoring = 1;
    
    // ========== 业务方法 ==========
    
    /**
     * 验证创建参数
     */
    public boolean isValid() {
        return userId != null && groupId != null;
    }
    
    /**
     * 获取关系标识（用于日志和调试）
     */
    public String getRelationIdentifier() {
        return String.format("user:%d:group:%d", userId, groupId);
    }
    
    /**
     * 判断监控是否开启
     */
    public boolean isMonitoringEnabled() {
        return isMonitoring != null && isMonitoring == 1;
    }
    
    /**
     * 判断监控是否暂停
     */
    public boolean isMonitoringPaused() {
        return isMonitoring != null && isMonitoring == 0;
    }
    
    /**
     * 获取监控状态描述
     */
    public String getMonitoringStatusDesc() {
        if (isMonitoring == null) {
            return "未知";
        }
        return isMonitoring == 1 ? "开启" : "暂停";
    }
    
    /**
     * 转换为实体对象
     */
    public SysUserGroupRelation toEntity() {
        SysUserGroupRelation relation = new SysUserGroupRelation();
        relation.setUserId(this.userId);
        relation.setGroupId(this.groupId);
        relation.setIsMonitoring(this.isMonitoring);
        return relation;
    }
}