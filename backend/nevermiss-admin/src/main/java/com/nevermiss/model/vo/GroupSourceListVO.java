package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.util.List;

@Data
@Schema(description = "群组来源列表")
public class GroupSourceListVO {

    @Schema(description = "平台身份列表")
    private List<PlatformIdentityVO> platformIdentities;

    @Schema(description = "群组来源列表")
    private List<GroupSourceVO> sources;

    @Schema(description = "统计")
    private GroupSourceStatsVO stats;
}
