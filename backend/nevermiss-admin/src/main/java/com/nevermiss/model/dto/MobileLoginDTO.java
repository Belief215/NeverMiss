package com.nevermiss.model.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

@Data
@Schema(description = "手机号登录参数")
public class MobileLoginDTO {

    @Schema(description = "手机号", example = "13800138000")
    private String mobile;
}
