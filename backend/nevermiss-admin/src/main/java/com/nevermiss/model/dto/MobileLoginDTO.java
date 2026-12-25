package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;
import lombok.ToString;

@Data
@ToString(exclude = "password")
@Schema(description = "手机号密码登录参数")
public class MobileLoginDTO {

    @Schema(description = "手机号", example = "13800138000")
    private String mobile;

    @Schema(description = "登录密码（默认必填；仅显式开启本地免密演示开关时可留空）")
    private String password;
}
