package com.nevermiss.service.impl;

import com.nevermiss.model.vo.DocumentStructureVO;
import com.nevermiss.service.DocumentStructureException;
import org.apache.poi.hssf.usermodel.HSSFWorkbook;
import org.apache.poi.ss.usermodel.Row;
import org.apache.poi.ss.usermodel.Sheet;
import org.apache.poi.ss.usermodel.Workbook;
import org.apache.poi.xssf.usermodel.XSSFWorkbook;
import org.apache.poi.xwpf.usermodel.XWPFDocument;
import org.apache.poi.xwpf.usermodel.XWPFTable;
import org.junit.jupiter.api.Test;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 文档结构提取（见 docs/specs/Assistant_Document_Generation.md 6.1）。
 *
 * <p>测试用 POI 现造真实文件后回读，形成闭环：若生成与提取对格式的理解
 * 有偏差，断言会直接暴露。
 *
 * <p>重点保护的不变量：
 * 1. 四种格式都能提取出段落/表格；
 * 2. 正文超出上限时截断并置 truncated，而非无声膨胀；
 * 3. 不支持的格式明确失败，不抛底层异常。
 */
class DocumentStructureServiceImplTest {

    private final DocumentStructureServiceImpl service = new DocumentStructureServiceImpl();

    // ---------- docx ----------

    @Test
    void extractsParagraphsAndTablesFromDocx() throws IOException {
        byte[] bytes = buildDocx();

        DocumentStructureVO vo = service.extract("f1", "报价单.docx", new ByteArrayInputStream(bytes));

        assertEquals("docx", vo.getKind());
        assertEquals("f1", vo.getFileId());
        assertFalse(vo.isTruncated());
        assertTrue(vo.getParagraphs().stream().anyMatch(p -> p.getText().contains("报价单")),
                "应提取到标题段落");
        assertEquals(1, vo.getTables().size(), "应提取到 1 个表格");
        assertEquals(List.of("序号", "项目"), vo.getTables().get(0).getHeaders());
        assertEquals(1, vo.getTables().get(0).getRows().size());
        assertEquals(List.of("1", "软件开发"), vo.getTables().get(0).getRows().get(0));
    }

    // ---------- xlsx ----------

    @Test
    void extractsSheetsAsTablesFromXlsx() throws IOException {
        byte[] bytes = buildXlsx();

        DocumentStructureVO vo = service.extract("f2", "台账.xlsx", new ByteArrayInputStream(bytes));

        assertEquals("xlsx", vo.getKind());
        assertEquals(1, vo.getTables().size());
        assertEquals(List.of("月份", "金额"), vo.getTables().get(0).getHeaders());
        // 数值应被格式化为整数而非 1.0
        assertEquals(List.of("1月", "1000"), vo.getTables().get(0).getRows().get(0));
        assertTrue(vo.getParagraphs().isEmpty(), "电子表格不应产生段落");
    }

    @Test
    void readsCachedFormulaValueNotFormulaText() throws IOException {
        // 公式单元格：模型应看到"数据"而不是 "=SUM(A1:A2)"
        byte[] bytes = buildXlsxWithFormula();

        DocumentStructureVO vo = service.extract("f3", "计算.xlsx", new ByteArrayInputStream(bytes));

        String flat = vo.getTables().get(0).getRows().toString();
        assertTrue(flat.contains("300"), "应读到公式的缓存计算值，实际: " + flat);
    }

    // ---------- doc ----------

    /**
     * .doc 只能读、不能用 POI 创建（HWPFDocument 无无参构造，write 仅接受 File），
     * 因此使用仓库内的合成 .doc 测试样本（内容全虚构，可自由再分发）。
     *
     * <p>样本缺失时**直接失败**而非跳过：一个静默跳过的测试等于没有测试
     * （曾因 return 跳过而制造过假绿）。
     */
    @Test
    void extractsParagraphsFromLegacyDoc() throws IOException {
        byte[] bytes = LegacyDocFixture.bytes();

        DocumentStructureVO vo = service.extract("f4", "模板.doc", new ByteArrayInputStream(bytes));

        assertEquals("doc", vo.getKind());
        assertFalse(vo.getParagraphs().isEmpty(), "应提取到 .doc 正文");
        // 回归：range.getTable(p) 只接受表格首段，早先在行尾段落调用会抛
        // IllegalArgumentException: This paragraph is not the first one in the table
        assertFalse(vo.getTables().isEmpty(), "应提取到 .doc 中的表格");
        assertFalse(vo.isTruncated(), "该样本未超上限");
    }

    // ---------- 截断与错误 ----------

    @Test
    void truncatesWhenContentExceedsLimit() throws IOException {
        byte[] bytes = buildLargeDocx();

        DocumentStructureVO vo = service.extract("f5", "超大.docx", new ByteArrayInputStream(bytes));

        assertTrue(vo.isTruncated(), "超出上限应标记 truncated");
        int total = vo.getParagraphs().stream().mapToInt(p -> p.getText().length()).sum();
        assertTrue(total <= DocumentStructureServiceImplAccess.maxChars(),
                "累计字符不得超过上限，实际 " + total);
    }

    @Test
    void rejectsUnsupportedFormat() {
        DocumentStructureException ex = assertThrows(DocumentStructureException.class,
                () -> service.extract("f6", "报告.pdf", new ByteArrayInputStream(new byte[]{1, 2, 3})));
        assertTrue(ex.getMessage().contains("unsupported"), "应给出明确的不支持提示");
    }

    @Test
    void rejectsFileWithoutExtension() {
        assertThrows(DocumentStructureException.class,
                () -> service.extract("f7", "noext", new ByteArrayInputStream(new byte[]{1})));
    }

    @Test
    void wrapsCorruptFileAsDocumentException() {
        // 扩展名合法但内容是垃圾：应转为 DocumentStructureException，而非泄漏 POI 内部异常
        DocumentStructureException ex = assertThrows(DocumentStructureException.class,
                () -> service.extract("f8", "broken.docx", new ByteArrayInputStream("not-a-zip".getBytes())));
        assertTrue(ex.getMessage().contains("failed"), "应包装为可读错误");
    }

    // ---------- 造样本 ----------

    private byte[] buildDocx() throws IOException {
        try (XWPFDocument doc = new XWPFDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            doc.createParagraph().createRun().setText("报价单");
            doc.createParagraph().createRun().setText("客户名称：__________");
            XWPFTable table = doc.createTable(2, 2);
            table.getRow(0).getCell(0).setText("序号");
            table.getRow(0).getCell(1).setText("项目");
            table.getRow(1).getCell(0).setText("1");
            table.getRow(1).getCell(1).setText("软件开发");
            doc.write(out);
            return out.toByteArray();
        }
    }

    private byte[] buildLargeDocx() throws IOException {
        try (XWPFDocument doc = new XWPFDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            // 每段 2000 字符（单段上限），造 20 段 => 40000 字符，超过 20000 上限
            for (int i = 0; i < 20; i++) {
                doc.createParagraph().createRun().setText("X".repeat(2000));
            }
            doc.write(out);
            return out.toByteArray();
        }
    }

    private byte[] buildXlsx() throws IOException {
        try (Workbook wb = new XSSFWorkbook(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            Sheet sheet = wb.createSheet("台账");
            Row header = sheet.createRow(0);
            header.createCell(0).setCellValue("月份");
            header.createCell(1).setCellValue("金额");
            Row data = sheet.createRow(1);
            data.createCell(0).setCellValue("1月");
            data.createCell(1).setCellValue(1000);
            wb.write(out);
            return out.toByteArray();
        }
    }

    private byte[] buildXlsxWithFormula() throws IOException {
        try (Workbook wb = new XSSFWorkbook(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            Sheet sheet = wb.createSheet("计算");
            Row r0 = sheet.createRow(0);
            r0.createCell(0).setCellValue("A");
            r0.createCell(1).setCellValue(100);
            Row r1 = sheet.createRow(1);
            r1.createCell(0).setCellValue("B");
            r1.createCell(1).setCellValue(200);
            Row r2 = sheet.createRow(2);
            r2.createCell(0).setCellValue("合计");
            r2.createCell(1).setCellFormula("SUM(B1:B2)");
            // 评估公式以获得缓存值，否则读回为 0
            wb.getCreationHelper().createFormulaEvaluator().evaluateAll();
            wb.write(out);
            return out.toByteArray();
        }
    }


    /** 最小合成 .doc 样本来源（全虚构，可自由再分发）；缺失时直接失败。 */
    private static final class LegacyDocFixture {
        static byte[] bytes() throws IOException {
            java.io.File f = new java.io.File("src/test/resources/fixtures/legacy-template.doc");
            if (!f.isFile()) {
                throw new IllegalStateException(
                        "缺少 .doc 测试样本: " + f.getAbsolutePath()
                                + "；该文件为合成测试样本（见 fixtures/generate-legacy-fixtures.sh），可自由再分发，必须随仓库提交");
            }
            return java.nio.file.Files.readAllBytes(f.toPath());
        }
    }

    /** 暴露上限常量供断言，避免测试里硬编码数字。 */
    private static final class DocumentStructureServiceImplAccess {
        static int maxChars() {
            return com.nevermiss.service.DocumentStructureService.MAX_TEMPLATE_CHARS;
        }
    }
}
