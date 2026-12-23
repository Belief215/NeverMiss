package com.nevermiss.model.vo;

import com.fasterxml.jackson.databind.annotation.JsonSerialize;
import com.fasterxml.jackson.databind.ser.std.ToStringSerializer;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.time.LocalDateTime;
import java.util.List;

/**
 * <p>
 * AI结构化产物视图对象
 * </p>
 *
 * @author nevermiss
 * @since 2026-03-24
 */
@Data
@Schema(description = "AI结构化产物信息")
public class ExtractedItemVO {

    @Schema(description = "主键ID", example = "123456789")
    @JsonSerialize(using = ToStringSerializer.class) // 解决Long精度丢失
    private Long id;

    @Schema(description = "租户ID", example = "tenant_001")
    private String tenantId;

    @Schema(description = "群组ID", example = "10001")
    @JsonSerialize(using = ToStringSerializer.class) // 解决Long精度丢失
    private Long groupId;

    @Schema(description = "任务发布时间", example = "8:45AM")
    private LocalDateTime taskCreationTime;

    @Schema(description = "平台类型", example = "wechat")
    private String platformType;

    @Schema(description = "所属群聊", example = "项目开发组")
    private String groupName;

    @Schema(description = "消息个数", example = "4")
    private Integer msgCount;

    @Schema(description = "来源消息ID列表", example = "[\"msg_1\",\"msg_2\"]")
    private List<String> sourceMsgIds;

    @Schema(description = "负责人列表", example = "[\"张三\",\"李四\"]")
    private List<String> owners;

    @Schema(description = "产物类型", example = "TASK")
    private String itemType;

    @Schema(description = "标题", example = "完成接口重构")
    private String title;

    @Schema(description = "详细内容")
    private String content;

    @Schema(description = "优先级", example = "P1")
    private String priority;

    @Schema(description = "截止时间")
    private LocalDateTime dueTime;

    @Schema(description = "AI推理说明")
    private String aiReasoning;

    @Schema(description = "重要性评分（0~100）", example = "85")
    private Integer importancePercentage;

    @Schema(description = "标签", example = "技术")
    private String tag;

    @Schema(description = "文件数量", example = "2")
    private Integer fileCount;

    @Schema(description = "状态（0-待处理,1-已处理）", example = "0")
    private Integer status;

    @Schema(description = "状态描述", example = "待处理")
    private String statusDesc;

    @Schema(description = "创建时间")
    private LocalDateTime createdAt;

    @Schema(description = "更新时间")
    private LocalDateTime updatedAt;

    @Schema(description = "是否已完成", example = "false")
    private Boolean done;

    @Schema(description = "是否紧急（P0/P1）", example = "true")
    private Boolean urgent;

    @Schema(description = "是否已过期", example = "false")
    private Boolean expired;

}
