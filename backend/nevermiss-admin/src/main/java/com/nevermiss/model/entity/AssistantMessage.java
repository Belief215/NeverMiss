package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import lombok.Data;

import java.time.LocalDateTime;

@Data
@TableName("assistant_message")
public class AssistantMessage {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    private String conversationId;
    private Long accountId;
    private String role;
    private String content;
    private String reasoning;
    private Integer thinkingDurationMs;
    private String citations;
    private LocalDateTime createdAt;
}
