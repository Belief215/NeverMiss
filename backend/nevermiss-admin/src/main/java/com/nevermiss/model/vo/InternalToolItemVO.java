package com.nevermiss.model.vo;

import com.fasterxml.jackson.databind.annotation.JsonSerialize;
import com.fasterxml.jackson.databind.ser.std.ToStringSerializer;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

/**
 * Compact read-only item shape returned to the assistant tools.
 * Kept intentionally small so the model prompt stays within budget.
 */
@Data
@Schema(description = "助理工具只读条目")
public class InternalToolItemVO {

    @Schema(description = "主键ID")
    @JsonSerialize(using = ToStringSerializer.class)
    private Long id;

    @Schema(description = "类型: TASK/SCHEDULE/FILE/INSIGHT, 文件时为 FILE")
    private String itemType;

    @Schema(description = "标题")
    private String title;

    @Schema(description = "内容摘要")
    private String content;

    @Schema(description = "优先级")
    private String priority;

    @Schema(description = "截止时间")
    private String dueTime;

    @Schema(description = "状态: 0-待处理, 1-已完成")
    private Integer status;

    @Schema(description = "所属群组ID")
    @JsonSerialize(using = ToStringSerializer.class)
    private Long groupId;

    @Schema(description = "所属群组名")
    private String groupName;

    @Schema(description = "负责人")
    private String owners;

    @Schema(description = "文件名(仅文件)")
    private String fileName;

    @Schema(description = "创建时间")
    private String createdAt;

    /**
     * 数据来源，用于区分两类文件：
     * {@code GROUP} = 群聊收到的文件；{@code GENERATED} = 助理生成的文档。
     *
     * <p>必须显式区分——否则会出现"群聊收到的文件里混着 AI 生成的文件"
     * 这种语义错误。
     */
    @Schema(description = "来源: GROUP-群聊收到, GENERATED-助理生成")
    private String source;
}
