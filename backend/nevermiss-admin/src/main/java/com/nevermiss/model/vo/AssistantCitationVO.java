package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

@Data
public class AssistantCitationVO {

    @Schema(description = "引用类型: task / file / insight")
    private String type;

    @Schema(description = "被引用对象 ID")
    private String id;

    @Schema(description = "展示标题")
    private String title;
}
