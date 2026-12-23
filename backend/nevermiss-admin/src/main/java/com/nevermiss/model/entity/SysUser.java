package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * <p>
 * 系统用户实体类
 * 对应数据库表：sys_user
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@TableName("sys_user")
public class SysUser {
    
    /**
     * 主键ID (雪花算法生成)
     */
    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    /**
     * NeverMiss 主账号ID。第一阶段允许为空，现有认证链路仍使用 sys_user.id。
     */
    private Long accountId;
    
    /**
     * 企业/租户ID (数据隔离核心)
     */
    private String tenantId;
    
    /**
     * 来源平台：1-飞书, 2-企业微信
     */
    private Integer platformType;
    
    /**
     * 第三方平台唯一标识 (AI以及系统识别用)
     */
    private String openId;
    
    /**
     * 跨应用唯一标识
     */
    private String unionId;
    
    /**
     * 用户真实姓名/昵称
     */
    private String nickname;
    
    /**
     * 头像URL
     */
    private String avatarUrl;
    
    /**
     * 企业邮箱
     */
    private String email;
    
    /**
     * 手机号
     */
    private String mobile;
    
    /**
     * 状态：1-正常, 0-禁用, 2-非激活
     */
    private Integer status = 2;
    
    /**
     * 用户账户创建时间
     */
    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createdAt;
    
    /**
     * 更新时间
     */
    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updatedAt;
    
    // ========== 业务方法 ==========
    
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
     * 判断用户是否正常
     */
    public boolean isNormal() {
        return status != null && status == 1;
    }
    
    /**
     * 判断用户是否禁用
     */
    public boolean isDisabled() {
        return status != null && status == 0;
    }
    
    /**
     * 获取用户显示名称（优先显示昵称）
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
     * 获取用户简略信息
     */
    public String getBriefInfo() {
        return String.format("%s (%s)", getDisplayName(), getPlatformTypeDesc());
    }
    
    /**
     * 验证用户信息是否完整
     */
    public boolean isValid() {
        return tenantId != null && !tenantId.trim().isEmpty() &&
               platformType != null &&
               openId != null && !openId.trim().isEmpty() &&
               nickname != null && !nickname.trim().isEmpty();
    }
}
