package com.nevermiss.common.enums;

import lombok.AllArgsConstructor;
import lombok.Getter;

// 消息处理状态枚举
@Getter
@AllArgsConstructor
public enum MessageStatus {

    PENDING(0, "待处理"),
    PROCESSED(1, "已处理"),
    FAILED(2, "处理失败");

    private final Integer code;
    private final String desc;
}
