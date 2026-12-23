package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * <p>
 * 用户-群组关系实体类
 * 对应数据库表：sys_user_group_relation
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@TableName("sys_user_group_relation")
public class SysUserGroupRelation {
    
    /**
     * 主键ID
     */
    @TableId(type = IdType.ASSIGN_ID)
    private Long id;
    
    /**
     * 对应 sys_user 表的主键ID
     */
    private Long userId;
    
    /**
     * 对应 sys_group 表的主键ID
     */
    private Long groupId;
    
    /**
     * 个人的AI监控状态：1-开启监控(绿色), 0-暂停监控
     */
    private Integer isMonitoring = 1;
    
    /**
     * 该用户进入该群的时间
     */
    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime joinTime;
    
    // ========== 关联对象（非数据库字段） ==========
    
    /**
     * 用户信息
     */
    @TableField(exist = false)
    private SysUser user;
    
    /**
     * 群组信息
     */
    @TableField(exist = false)
    private SysGroup group;
    
    // ========== 业务方法 ==========
    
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
     * 开启监控
     */
    public void enableMonitoring() {
        this.isMonitoring = 1;
    }
    
    /**
     * 暂停监控
     */
    public void pauseMonitoring() {
        this.isMonitoring = 0;
    }
    
    /**
     * 验证关系是否有效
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
     * 判断是否为同一租户的关系
     * 需要关联查询用户和群组的租户信息
     */
    public boolean isSameTenant(SysUser user, SysGroup group) {
        if (user == null || group == null) {
            return false;
        }
        return user.getTenantId() != null && 
               group.getTenantId() != null && 
               user.getTenantId().equals(group.getTenantId());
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
     * 获取简略信息
     */
    public String getBriefInfo() {
        String userInfo = user != null ? user.getDisplayName() : "用户" + userId;
        String groupInfo = group != null ? group.getName() : "群组" + groupId;
        return String.format("%s -> %s (%s)", userInfo, groupInfo, getMonitoringStatusDesc());
    }
}