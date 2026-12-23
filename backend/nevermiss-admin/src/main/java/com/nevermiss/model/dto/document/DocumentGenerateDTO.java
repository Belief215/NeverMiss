package com.nevermiss.model.dto.document;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import lombok.Data;

import java.util.ArrayList;
import java.util.List;

/**
 * 文档生成请求（用户在前端确认提案后提交）。
 *
 * <p>与 Python 侧 {@code DocumentContent} 的约束对齐（见
 * {@code docs/specs/Assistant_Document_Generation.md} 6.4）：这是第二道边界校验，
 * 不假设前一道一定生效。
 */
@Data
@Schema(description = "文档生成请求")
public class DocumentGenerateDTO {

    /**
     * 动作：{@code GENERATE}（按模板填充）或 {@code CREATE}（从零创建）。
     *
     * <p>用枚举而不是布尔：将来再加动作时，布尔会变成"true 到底是哪个"的谜题。
     */
    public enum Action {
        /** 按用户附加的参考文件就地填充。 */
        GENERATE,
        /** 从零创建，**不需要**参考文件。 */
        CREATE
    }

    @Schema(description = "动作：GENERATE=按模板填充；CREATE=从零创建")
    private Action action = Action.GENERATE;

    /**
     * 参考文件 ID。
     *
     * <p>`GENERATE` 必填——缺少时由服务端拒绝（见 {@code requireTemplate}），
     * 不用 `@NotNull`：从零创建时它本就该为空，注解会让那个合法请求无法通过校验。
     */
    @Schema(description = "参考文件ID（生成所依据的原文件；从零创建时留空）")
    private Long referenceFileId;

    @Schema(description = "输出文件名（服务端会再消毒一次）")
    @NotBlank
    @Size(max = 200)
    private String fileName;

    @Schema(description = "输出格式")
    @NotBlank
    @Size(max = 16)
    private String outputKind;

    /** 填充内容。`GENERATE` 必填，由服务端校验（同上，不能用 @NotNull）。 */
    @Schema(description = "填充内容（按模板填充时必填）")
    @Valid
    private Content content;

    /** 从零创建的内容。`CREATE` 必填，由服务端校验。 */
    @Schema(description = "从零创建的内容（从零创建时必填）")
    @Valid
    private CreateContent createContent;

    @Data
    @Schema(description = "填充内容")
    public static class Content {

        @Valid
        @Size(max = 2000, message = "段落数超出上限")
        private List<ParagraphPatch> paragraphs = new ArrayList<>();

        @Valid
        @Size(max = 500, message = "表格数超出上限")
        private List<TablePatch> tables = new ArrayList<>();
    }

    @Data
    @Schema(description = "段落填充")
    public static class ParagraphPatch {
        @NotNull
        @Max(10_000)
        private Integer index;

        @Size(max = 10_000)
        private String text = "";

        @Size(max = 64)
        private String style;
    }

    @Data
    @Schema(description = "表格填充")
    public static class TablePatch {

        @NotNull
        @Max(1_000)
        private Integer index;

        @Size(max = 100)
        private List<String> headers = new ArrayList<>();

        @Size(max = 10_000)
        private List<List<String>> rows = new ArrayList<>();
    }

    /**
     * 从零创建的内容。
     *
     * <p>与 {@link Content} 的区别：这里没有模板，因此**没有 index**——
     * 顺序即写入顺序。所有字段都由服务端渲染成固定结构，
     * 模型给的只是结构化文本，不接触 OOXML 字节。
     */
    @Data
    @Schema(description = "从零创建的内容")
    public static class CreateContent {

        @Size(max = 200)
        private String title = "";

        @Valid
        @Size(max = 500, message = "段落块数超出上限")
        private List<SectionInput> sections = new ArrayList<>();

        @Valid
        @Size(max = 100, message = "工作表数超出上限")
        private List<SheetInput> sheets = new ArrayList<>();
    }

    @Data
    @Schema(description = "从零创建的一段内容")
    public static class SectionInput {

        @Size(max = 200)
        private String heading;

        @Size(max = 10_000)
        private String body = "";

        @Size(max = 200)
        private List<String> bullets = new ArrayList<>();
    }

    @Data
    @Schema(description = "从零创建的一张工作表")
    public static class SheetInput {

        @Size(max = 64)
        private String name = "";

        @Size(max = 100)
        private List<String> headers = new ArrayList<>();

        @Size(max = 10_000)
        private List<List<String>> rows = new ArrayList<>();
    }
}
