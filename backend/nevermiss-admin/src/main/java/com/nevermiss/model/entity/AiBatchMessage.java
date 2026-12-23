package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import lombok.Data;

import java.time.LocalDateTime;

@Data
@TableName("ai_batch_message")
public class AiBatchMessage {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    private String batchId;
    private Long rawMessageId;
    private LocalDateTime createdAt;
}
