package com.nevermiss.common.enums;

import com.baomidou.mybatisplus.annotation.EnumValue;
import lombok.Getter;

@Getter
public enum PlatformType {
    FEISHU(1,"飞书"),
    BUSINESSWECHAT(2,"企业微信");

    @EnumValue //标记这个字段是数据库存储的值
    private final int code;
    private final String desc;


    PlatformType(int code,String desc) {
        this.desc = desc;
        this.code = code;
    }
}
