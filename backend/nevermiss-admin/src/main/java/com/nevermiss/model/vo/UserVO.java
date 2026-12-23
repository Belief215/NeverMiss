package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * <p>
 * 用户信息视图对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "用户信息")
public class UserVO {
    
    @Schema(description = "用户ID", example = "123456789")
    private String id;
    
    @Schema(description = "租户ID", example = "tenant_001")
    private String tenantId;
    
    @Schema(description = "来源平台", example = "1")
    private Integer platformType;
    
    @Schema(description = "平台类型描述", example = "飞书")
    private String platformTypeDesc;
    
    @Schema(description = "OpenID", example = "ou_123456")
    private String openId;
    
    @Schema(description = "UnionID", example = "union_123456")
    private String unionId;
    
    @Schema(description = "用户昵称", example = "张三")
    private String nickname;
    
    @Schema(description = "用户显示名称", example = "张三")
    private String displayName;
    
    @Schema(description = "头像URL", example = "https://example.com/avatar.jpg")
    private String avatarUrl;
    
    @Schema(description = "企业邮箱", example = "zhangsan@company.com")
    private String email;
    
    @Schema(description = "手机号", example = "13800138000")
    private String mobile;
    
    @Schema(description = "状态", example = "1")
    private Integer status;
    
    @Schema(description = "状态描述", example = "正常")
    private String statusDesc;
    
    @Schema(description = "创建时间")
    private LocalDateTime createdAt;
    
    @Schema(description = "更新时间")
    private LocalDateTime updatedAt;
    
    @Schema(description = "是否正常", example = "true")
    private Boolean normal;
    
    @Schema(description = "是否禁用", example = "false")
    private Boolean disabled;

    @Schema(description = "登录令牌")
    private String token;

    @Schema(description = "令牌类型", example = "Bearer")
    private String tokenType;

    
    @Schema(description = "所属群组数量", example = "3")
    private Integer groupCount = 0;
    
    @Schema(description = "发送消息总数", example = "150")
    private Integer messageCount = 0;
    
    @Schema(description = "今日发送消息数", example = "5")
    private Integer todayMessageCount = 0;
    
    @Schema(description = "最后活跃时间")
    private LocalDateTime lastActiveTime;
    
    @Schema(description = "是否在线", example = "false")
    private Boolean online = false;
    
    @Schema(description = "角色", example = "普通用户")
    private String role = "普通用户";
    
    @Schema(description = "部门", example = "技术部")
    private String department;
    
    @Schema(description = "职位", example = "高级工程师")
    private String position;

    
    /**
     * 获取状态描述
     */
    public String getStatusDesc() {
        if (status == null) {
            return "未知";
        }
        switch (status) {
            case 1: return "正常";
            case 0: return "禁用";
            case 2: return "非激活";
            default: return "未知状态";
        }
    }
    
    /**
     * 获取平台类型描述
     */
    public String getPlatformTypeDesc() {
        if (platformType == null) {
            return "未知";
        }
        switch (platformType) {
            case 1: return "飞书";
            case 2: return "企业微信";
            default: return "未知平台";
        }
    }
    
    /**
     * 获取用户显示名称
     */
    public String getDisplayName() {
        if (nickname != null && !nickname.trim().isEmpty()) {
            return nickname;
        }
        if (email != null && !email.trim().isEmpty()) {
            return email.split("@")[0];
        }
        return "用户" + (id != null ? id.toString() : "");
    }
    
    /**
     * 判断用户是否正常
     */
    public Boolean getNormal() {
        return status != null && status == 1;
    }
    
    /**
     * 判断用户是否禁用
     */
    public Boolean getDisabled() {
        return status != null && status == 0;
    }
    
    /**
     * 获取用户简略信息
     */
    public String getBriefInfo() {
        return String.format("%s (%s)", getDisplayName(), getPlatformTypeDesc());
    }
}
