package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.util.List;

/**
 * 文档结构摘要（供助理工具理解模板）。
 *
 * <p>用途见 {@code docs/specs/Assistant_Document_Generation.md} 6.1。
 * 只暴露结构信息，不返回原文件字节；正文长度受上限约束，超出时
 * {@link #truncated} 为 true。
 */
@Data
@Schema(description = "文档结构摘要")
public class DocumentStructureVO {

    @Schema(description = "文件ID")
    private String fileId;

    @Schema(description = "文件名")
    private String fileName;

    @Schema(description = "原始格式：docx/xlsx/doc/xls")
    private String kind;

    @Schema(description = "段落列表（仅 doc/docx）")
    private List<ParagraphVO> paragraphs;

    @Schema(description = "表格列表")
    private List<TableVO> tables;

    @Schema(description = "正文是否因超出上限被截断")
    private boolean truncated;

    @Data
    @Schema(description = "段落")
    public static class ParagraphVO {
        @Schema(description = "段落序号")
        private int index;

        @Schema(description = "段落文字")
        private String text;

        @Schema(description = "样式名，可能为空")
        private String style;
    }

    @Data
    @Schema(description = "表格")
    public static class TableVO {
        @Schema(description = "表格序号")
        private int index;

        @Schema(description = "表头（首行）")
        private List<String> headers;

        @Schema(description = "数据行（不含首行）")
        private List<List<String>> rows;
    }
}
