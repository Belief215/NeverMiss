package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * <p>
 * 系统群组实体类
 * 对应数据库表：sys_group
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-17
 */
@Data
@TableName("sys_group")
public class SysGroup {
    
    /**
     * 主键ID (雪花算法生成)
     */
    @TableId(type = IdType.ASSIGN_ID)
    private Long id;
    
    /**
     * 企业/租户ID (数据隔离核心)
     */
    private String tenantId;
    
    /**
     * 平台类型：1-飞书, 2-企业微信
     */
    private Integer platformType;
    
    /**
     * 第三方平台的群聊唯一ID (如飞书的 chat_id)
     */
    private String openChatId;
    
    /**
     * 群名称 (如：产品研发组)
     */
    private String name;
    
    /**
     * 群成员总数 (动态数据，通过API定期同步更新)
     */
    private Integer memberCount;
    
    /**
     * 群头像URL
     */
    private String avatarUrl;

    /**
     * 群主平台ID（飞书为 open_id）。
     *
     * <p>平台群聊 ≠ NeverMiss 账号，此处只存平台侧身份。用于「仅群聊所有者
     * 可删群文件」的判定，以及群聊卡片上的群主展示。
     */
    private String ownerId;

    /**
     * 群主显示名。同步时解析并落库，**仅用于展示**；
     * 不做权限判定（权限只看 {@link #ownerId}）。
     */
    private String ownerName;
    
    /**
     * 状态：1-正常, 0-已解散/机器人被踢出
     */
    private Integer status;
    
    /**
     * 机器人首次被拉入该群的时间
     */
    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createdAt;
    
    /**
     * 更新时间
     */
    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updatedAt;

    
    /**
     * 判断群组是否正常
     */
    public boolean isNormal() {
        return status != null && status == 1;
    }
    
    /**
     * 判断群组是否已解散
     */
    public boolean isDissolved() {
        return status != null && status == 0;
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
}