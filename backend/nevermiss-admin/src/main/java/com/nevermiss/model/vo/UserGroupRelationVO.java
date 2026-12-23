package com.nevermiss.model.vo;

import com.nevermiss.model.entity.SysUserGroupRelation;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * <p>
 * 用户-群组关系视图对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "用户-群组关系信息")
public class UserGroupRelationVO {
    
    @Schema(description = "关系ID", example = "1234567890123456789")
    private Long id;
    
    @Schema(description = "用户ID", example = "1234567890123456789")
    private Long userId;
    
    @Schema(description = "群组ID", example = "9876543210987654321")
    private Long groupId;
    
    @Schema(description = "个人的AI监控状态：1-开启监控, 0-暂停监控", example = "1")
    private Integer isMonitoring;
    
    @Schema(description = "监控状态描述", example = "开启")
    private String monitoringStatusDesc;
    
    @Schema(description = "该用户进入该群的时间")
    private LocalDateTime joinTime;
    
    // ========== 用户信息 ==========
    
    @Schema(description = "用户信息")
    private UserVO user;
    
    @Schema(description = "用户昵称", example = "张三")
    private String userName;
    
    @Schema(description = "用户头像URL", example = "https://example.com/user-avatar.jpg")
    private String userAvatarUrl;
    
    @Schema(description = "用户邮箱", example = "zhangsan@company.com")
    private String userEmail;
    
    @Schema(description = "用户手机号", example = "13800138000")
    private String userMobile;
    
    // ========== 群组信息 ==========
    
    @Schema(description = "群组信息")
    private GroupVO group;
    
    @Schema(description = "群组名称", example = "产品研发组")
    private String groupName;
    
    @Schema(description = "群组头像URL", example = "https://example.com/group-avatar.jpg")
    private String groupAvatarUrl;
    
    @Schema(description = "群组成员总数", example = "50")
    private Integer groupMemberCount;
    
    @Schema(description = "群组平台类型", example = "1")
    private Integer groupPlatformType;
    
    @Schema(description = "群组平台类型描述", example = "飞书")
    private String groupPlatformTypeDesc;
    
    // ========== 扩展字段 ==========
    
    @Schema(description = "用户在群组中的消息总数", example = "150")
    private Integer messageCount = 0;
    
    @Schema(description = "用户今日在群组中的消息数", example = "5")
    private Integer todayMessageCount = 0;
    
    @Schema(description = "用户最后在群组中发言时间")
    private LocalDateTime lastMessageTime;
    
    @Schema(description = "用户是否在群组中活跃", example = "true")
    private Boolean active = false;
    
    @Schema(description = "用户在群组中的角色", example = "普通成员")
    private String role = "普通成员";
    
    @Schema(description = "用户加入天数", example = "30")
    private Long joinDays;
    
    // ========== 业务方法 ==========
    
    /**
     * 从实体对象转换
     */
    public static UserGroupRelationVO fromEntity(SysUserGroupRelation entity) {
        if (entity == null) {
            return null;
        }
        
        UserGroupRelationVO vo = new UserGroupRelationVO();
        vo.setId(entity.getId());
        vo.setUserId(entity.getUserId());
        vo.setGroupId(entity.getGroupId());
        vo.setIsMonitoring(entity.getIsMonitoring());
        vo.setJoinTime(entity.getJoinTime());
        
        // 设置监控状态描述
        vo.setMonitoringStatusDesc(vo.getMonitoringStatusDesc());
        
        return vo;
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
     * 判断监控是否开启
     */
    public Boolean getMonitoringEnabled() {
        return isMonitoring != null && isMonitoring == 1;
    }
    
    /**
     * 判断监控是否暂停
     */
    public Boolean getMonitoringPaused() {
        return isMonitoring != null && isMonitoring == 0;
    }
    
    /**
     * 获取用户显示名称
     */
    public String getUserDisplayName() {
        if (user != null && user.getDisplayName() != null) {
            return user.getDisplayName();
        }
        if (userName != null && !userName.trim().isEmpty()) {
            return userName;
        }
        return "用户" + (userId != null ? userId.toString() : "");
    }
    
    /**
     * 获取群组显示名称
     */
    public String getGroupDisplayName() {
        if (group != null && group.getName() != null) {
            return group.getName();
        }
        if (groupName != null && !groupName.trim().isEmpty()) {
            return groupName;
        }
        return "群组" + (groupId != null ? groupId.toString() : "");
    }
    
    /**
     * 获取关系标识
     */
    public String getRelationIdentifier() {
        return String.format("%s -> %s", getUserDisplayName(), getGroupDisplayName());
    }
    
    /**
     * 获取简略信息
     */
    public String getBriefInfo() {
        return String.format("%s -> %s (%s)", 
                getUserDisplayName(), 
                getGroupDisplayName(), 
                getMonitoringStatusDesc());
    }
    
    /**
     * 计算加入天数
     */
    public Long getJoinDays() {
        if (joinTime == null) {
            return null;
        }
        LocalDateTime now = LocalDateTime.now();
        java.time.Duration duration = java.time.Duration.between(joinTime, now);
        return duration.toDays();
    }
    
    /**
     * 判断用户是否在群组中活跃（最近7天有发言）
     */
    public Boolean getActive() {
        if (lastMessageTime == null) {
            return false;
        }
        LocalDateTime sevenDaysAgo = LocalDateTime.now().minusDays(7);
        return lastMessageTime.isAfter(sevenDaysAgo);
    }
    
    /**
     * 获取群组平台类型描述
     */
    public String getGroupPlatformTypeDesc() {
        if (groupPlatformType == null) {
            return "未知";
        }
        switch (groupPlatformType) {
            case 1: return "飞书";
            case 2: return "企业微信";
            default: return "未知平台";
        }
    }
    
    /**
     * 填充用户信息
     */
    public void fillUserInfo(UserVO userVo) {
        if (userVo == null) {
            return;
        }
        this.user = userVo;
        this.userName = userVo.getNickname();
        this.userAvatarUrl = userVo.getAvatarUrl();
        this.userEmail = userVo.getEmail();
        this.userMobile = userVo.getMobile();
    }
    
    /**
     * 填充群组信息
     */
    public void fillGroupInfo(GroupVO groupVo) {
        if (groupVo == null) {
            return;
        }
        this.group = groupVo;
        this.groupName = groupVo.getName();
        this.groupAvatarUrl = groupVo.getAvatarUrl();
        this.groupMemberCount = groupVo.getMemberCount();
        this.groupPlatformType = groupVo.getPlatformType();
        this.groupPlatformTypeDesc = groupVo.getPlatformTypeDesc();
    }
}