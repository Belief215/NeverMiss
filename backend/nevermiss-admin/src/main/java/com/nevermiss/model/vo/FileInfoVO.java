package com.nevermiss.model.vo;


import com.fasterxml.jackson.databind.annotation.JsonSerialize;
import com.fasterxml.jackson.databind.ser.std.ToStringSerializer;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

@Data
@Schema(description = "文件信息")
public class FileInfoVO {
    @Schema(description = "文件ID", example = "123456789")
    @JsonSerialize(using = ToStringSerializer.class)
    private Long id;
    @Schema(description = "文件名称", example = "test.txt")
    private String name;
    @Schema(description = "文件大小", example = "2.1MB") //在发给前端时先换算处理，最终返回字符串
    private String size;
    @Schema(description = "文件类型", example = "text/plain")
    private String type;
    @Schema(description = "所属群聊", example = "开发项目组二群")
    private String groupName;
    @Schema(description = "文件上传时间", example = "2023-03-24 10:00:00") //在发给前端后，前端要计算当前时间差
    private String uploadTime;

    /**
     * 来源：{@code GROUP}=群聊收到的文件；{@code GENERATED}=助理生成的文件。
     *
     * <p>选择参考文件时需要区分——否则"群聊收到的文件"里会混进 AI 生成的文件。
     */
    private String source;
}
