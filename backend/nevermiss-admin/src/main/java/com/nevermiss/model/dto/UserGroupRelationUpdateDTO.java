package com.nevermiss.model.dto;

import com.nevermiss.model.entity.SysUserGroupRelation;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import lombok.Data;

/**
 * <p>
 * 用户-群组关系更新数据传输对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "用户-群组关系更新参数")
public class UserGroupRelationUpdateDTO {
    
    @Schema(description = "关系ID", required = true, example = "1234567890123456789")
    @NotNull(message = "关系ID不能为空")
    private Long id;
    
    @Schema(description = "个人的AI监控状态：1-开启监控, 0-暂停监控", example = "1")
    private Integer isMonitoring;

    
    /**
     * 验证更新参数
     */
    public boolean isValid() {
        return id != null && (isMonitoring != null);
    }
    
    /**
     * 是否有监控状态更新
     */
    public boolean hasMonitoringUpdate() {
        return isMonitoring != null;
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
            return "未变更";
        }
        return isMonitoring == 1 ? "开启" : "暂停";
    }
    
    /**
     * 获取更新描述（用于日志）
     */
    public String getUpdateDescription() {
        StringBuilder sb = new StringBuilder();
        if (hasMonitoringUpdate()) {
            sb.append("监控状态:").append(getMonitoringStatusDesc()).append(" ");
        }
        return sb.toString().trim();
    }
    
    /**
     * 应用更新到实体对象
     */
    public void applyToEntity(SysUserGroupRelation entity) {
        if (entity == null) {
            return;
        }
        
        if (hasMonitoringUpdate()) {
            entity.setIsMonitoring(this.isMonitoring);
        }
    }
}