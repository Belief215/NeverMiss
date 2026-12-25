package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import com.fasterxml.jackson.annotation.JsonIgnore;
import lombok.Data;
import lombok.ToString;

import java.time.LocalDateTime;

/**
 * NeverMiss 主账号。
 */
@Data
@ToString(exclude = "passwordHash")
@TableName("sys_account")
public class SysAccount {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    private String mobile;

    @JsonIgnore
    private String passwordHash;

    private String nickname;

    private String avatarUrl;

    /**
     * 状态：1-正常，0-禁用。
     */
    private Integer status = 1;

    private LocalDateTime createdAt;

    private LocalDateTime updatedAt;
}
