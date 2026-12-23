package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import lombok.Data;

import java.time.LocalDateTime;

@Data
@TableName("ai_batch")
public class AiBatch {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    private String batchId;
    private String tenantId;
    private Long groupId;
    private String batchType;
    private String status;
    private Integer attempt;
    private String leaseOwner;
    private LocalDateTime leaseUntil;
    private String requestHash;
    private String responseHash;
    private String errorCode;
    private String errorMessage;
    private LocalDateTime createdAt;
    private LocalDateTime updatedAt;
}
