package com.nevermiss.model.vo;

import com.fasterxml.jackson.databind.annotation.JsonSerialize;
import com.fasterxml.jackson.databind.ser.std.ToStringSerializer;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDateTime;

@Data
@Schema(description = "群组来源")
public class GroupSourceVO {

    @Schema(description = "群组ID")
    @JsonSerialize(using = ToStringSerializer.class)
    private Long groupId;

    @Schema(description = "租户ID")
    private String tenantId;

    @Schema(description = "来源平台")
    private Integer platformType;

    @Schema(description = "来源平台描述")
    private String platformTypeDesc;

    @Schema(description = "群组名称")
    private String name;

    @Schema(description = "群组描述")
    private String description;

    @Schema(description = "成员数")
    private Integer memberCount;

    /**
     * 群主显示名。
     *
     * <p>注意：这是**平台群聊**的群主，不是 NeverMiss 账号——两者不是一回事，
     * 因此只用于群聊卡片展示，不参与账号身份或权限判定。
     * 未同步到时为 null，前端不显示占位文案。
     */
    @Schema(description = "群主显示名（平台侧，仅用于展示）")
    private String ownerName;

    @Schema(description = "是否开启监听")
    private Boolean monitoringEnabled;

    @Schema(description = "平台身份ID")
    @JsonSerialize(using = ToStringSerializer.class)
    private Long platformIdentityId;

    @Schema(description = "最后消息时间")
    private LocalDateTime lastMessageAt;

    @Schema(description = "今日消息数")
    private Long dailyMessageCount;

    @Schema(description = "提取任务数")
    private Long extractedTaskCount;

    @Schema(description = "关键提醒数")
    private Long prioritySignalCount;
}
