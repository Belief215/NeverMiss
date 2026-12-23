package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDateTime;

@Data
@Schema(description = "AI洞察原文上下文消息")
public class InsightContextMessageVO {

    @Schema(description = "原始消息ID")
    private String messageId;

    @Schema(description = "发送人名称")
    private String senderName;

    @Schema(description = "发送人OpenID")
    private String senderOpenId;

    @Schema(description = "消息内容")
    private String content;

    @Schema(description = "消息类型")
    private String messageType;

    @Schema(description = "文件名")
    private String fileName;

    @Schema(description = "飞书文件Key")
    private String fileKey;

    @Schema(description = "飞书图片Key")
    private String imageKey;

    @Schema(description = "创建时间")
    private LocalDateTime createdAt;

    @Schema(description = "展示时间")
    private String timeText;

    @Schema(description = "是否当前用户发送")
    private Boolean isMe;
}
