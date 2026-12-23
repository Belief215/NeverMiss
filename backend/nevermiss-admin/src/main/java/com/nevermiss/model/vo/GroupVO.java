package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * <p>
 * 群组信息视图对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-17
 */
@Data
@Schema(description = "群组信息")
public class GroupVO {
    
    @Schema(description = "群组ID", example = "123456789")
    private Long id;
    
    @Schema(description = "租户ID", example = "tenant_001")
    private String tenantId;
    
    @Schema(description = "平台类型", example = "1")
    private Integer platformType;
    
    @Schema(description = "平台类型描述", example = "飞书")
    private String platformTypeDesc;
    
    @Schema(description = "群聊ID", example = "chat_123456")
    private String openChatId;
    
    @Schema(description = "群名称", example = "产品研发组")
    private String name;
    
    @Schema(description = "群成员总数", example = "50")
    private Integer memberCount;
    
    @Schema(description = "群头像URL", example = "https://example.com/avatar.jpg")
    private String avatarUrl;

    @Schema(description = "群主平台ID（飞书为 open_id）")
    private String ownerId;

    @Schema(description = "群主显示名")
    private String ownerName;
    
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
    
    @Schema(description = "是否已解散", example = "false")
    private Boolean dissolved;
    
    @Schema(description = "今日消息数", example = "10")
    private Integer todayMessageCount = 0;
    
    @Schema(description = "活跃用户数", example = "15")
    private Integer activeUserCount = 0;
    
    @Schema(description = "最后活跃时间")
    private LocalDateTime lastActiveTime;
}