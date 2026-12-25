package com.nevermiss.common.enums;

import com.baomidou.mybatisplus.annotation.EnumValue;
import lombok.Getter;

/**
 * 统一消息源平台类型（单一事实源）。
 *
 * <p>通用 Webhook 作为标准化入站地基（code=3），飞书等第三方平台作为适配对象接入；
 * 禁止在实体或业务服务中再散落手写 platformType switch。
 */
@Getter
public enum PlatformType {
    FEISHU(1, "飞书", "feishu"),
    BUSINESSWECHAT(2, "企业微信", "wechat"),
    WEBHOOK(3, "Webhook", "webhook");

    @EnumValue // 标记这个字段是数据库存储的值
    private final int code;
    private final String desc;
    private final String slug;

    PlatformType(int code, String desc, String slug) {
        this.code = code;
        this.desc = desc;
        this.slug = slug;
    }

    public static PlatformType fromCode(Integer code) {
        if (code == null) {
            return null;
        }
        for (PlatformType type : values()) {
            if (type.code == code) {
                return type;
            }
        }
        return null;
    }

    public static String descOf(Integer code) {
        if (code == null) {
            return "未知";
        }
        PlatformType type = fromCode(code);
        return type == null ? "未知平台" : type.desc;
    }

    public static String slugOf(Integer code) {
        PlatformType type = fromCode(code);
        return type == null ? "unknown" : type.slug;
    }
}
