package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDateTime;

/**
 * <p>
 * 原始消息信息视图对象
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Data
@Schema(description = "原始消息信息")
public class RawMessageVO {
    
    @Schema(description = "消息ID", example = "123456789")
    private Long id;
    
    @Schema(description = "租户ID", example = "tenant_001")
    private String tenantId;
    
    @Schema(description = "所属群组ID", example = "123456789")
    private Long groupId;
    
    @Schema(description = "群组名称", example = "产品研发组")
    private String groupName;
    
    @Schema(description = "幂等键", example = "tenant_001:event_123456")
    private String idempotencyKey;
    
    @Schema(description = "平台类型", example = "1")
    private Integer platformType;
    
    @Schema(description = "平台类型描述", example = "飞书")
    private String platformTypeDesc;
    
    @Schema(description = "事件ID", example = "event_123456")
    private String eventId;
    
    @Schema(description = "消息ID", example = "msg_123456")
    private String messageId;
    
    @Schema(description = "父消息ID", example = "msg_123455")
    private String parentId;
    
    @Schema(description = "发送人标识", example = "user_123456")
    private String senderOpenId;
    
    @Schema(description = "发送人姓名", example = "张三")
    private String senderName;
    
    @Schema(description = "发送人头像", example = "https://example.com/avatar.jpg")
    private String senderAvatar;
    
    @Schema(description = "原始文本内容", example = "大家好，今天会议的主要内容是...")
    private String text;
    
    @Schema(description = "消息摘要", example = "大家好，今天会议的主要内容是...")
    private String messageSummary;
    
    @Schema(description = "文本哈希值", example = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    private String textHash;
    
    @Schema(description = "创建时间")
    private LocalDateTime createdAt;
    
    @Schema(description = "更新时间")
    private LocalDateTime updatedAt;
    
    @Schema(description = "是否为回复消息", example = "false")
    private Boolean replyMessage;
    
    @Schema(description = "是否为空消息", example = "false")
    private Boolean emptyMessage;
    
    // ========== 扩展字段 ==========
    
    @Schema(description = "回复数量", example = "3")
    private Integer replyCount = 0;
    
    @Schema(description = "是否已处理", example = "true")
    private Boolean processed = false;
    
    @Schema(description = "处理时间")
    private LocalDateTime processedAt;
    
    @Schema(description = "AI提取结果数量", example = "2")
    private Integer extractionCount = 0;
    
    @Schema(description = "消息长度", example = "25")
    private Integer messageLength;
    
    /**
     * 计算消息长度
     */
    public Integer getMessageLength() {
        if (text == null) {
            return 0;
        }
        return text.length();
    }
    
    /**
     * 获取消息摘要
     */
    public String getMessageSummary() {
        if (text == null || text.isEmpty()) {
            return "[空消息]";
        }
        if (text.length() <= 50) {
            return text;
        }
        return text.substring(0, 50) + "...";
    }
}