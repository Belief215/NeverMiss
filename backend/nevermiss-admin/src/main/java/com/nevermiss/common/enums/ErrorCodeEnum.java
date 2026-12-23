package com.nevermiss.common.enums;

import lombok.Getter;

@Getter
public enum ErrorCodeEnum {
    USER_NOT_FOUND(404, "用户不存在"),
    PARAM_ERROR(400, "参数校验失败"),
    UNAUTHORIZED(401, "未授权，请先登录"),
    SYSTEM_ERROR(500, "服务器异常，这不是你的问题");

    private final Integer code;
    private final String msg;

    ErrorCodeEnum(Integer code, String msg) {
        this.code = code;
        this.msg = msg;
    }

}