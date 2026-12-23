package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import lombok.Data;

import java.time.LocalDateTime;

@Data
@TableName("ai_batch_operation")
public class AiBatchOperation {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    private String batchId;
    private Integer operationIndex;
    private Integer action;
    private Long targetId;
    private Long resultItemId;
    private String resultJson;
    private String status;
    private LocalDateTime createdAt;
    private LocalDateTime updatedAt;
}
