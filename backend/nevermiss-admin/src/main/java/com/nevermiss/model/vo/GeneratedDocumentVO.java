package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

/**
 * 生成文档的结果（供前端下载）。
 *
 * <p>用途见 {@code docs/specs/Assistant_Document_Generation.md} G3。
 */
@Data
@Schema(description = "生成文档结果")
public class GeneratedDocumentVO {

    @Schema(description = "生成文档ID（用于下载）")
    private String id;

    @Schema(description = "输出文件名")
    private String fileName;

    @Schema(description = "输出格式")
    private String kind;

    @Schema(description = "文件大小（字节）")
    private Long fileSize;

    @Schema(description = "预签名下载地址")
    private String downloadUrl;
}
