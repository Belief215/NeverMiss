package com.nevermiss.service.impl;

import com.nevermiss.model.dto.document.DocumentGenerateDTO;
import com.nevermiss.model.entity.GeneratedDocument;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.model.mapper.GeneratedDocumentMapper;
import com.nevermiss.model.mapper.SysFileMapper;
import com.nevermiss.model.vo.GeneratedDocumentVO;
import com.nevermiss.service.DocumentGenerationException;
import com.nevermiss.service.MinioStorageService;
import com.nevermiss.service.model.ObjectStorageResult;
import org.apache.poi.xssf.usermodel.XSSFWorkbook;
import org.apache.poi.xwpf.usermodel.XWPFDocument;
import org.apache.poi.xwpf.usermodel.XWPFTable;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 文档生成（见 docs/specs/Assistant_Document_Generation.md G3）。
 *
 * <p>重点保护的不变量：
 * 1. 模板必须属于可见范围，越权一律拒绝；
 * 2. 就地替换：模板样式保留，而非重建白纸黑字；
 * 3. 内容与模板不匹配时尽力填充，不因越界/列数不符而失败；
 * 4. 生成物能回读打开——不给用户损坏文件；
 * 5. 文件名消毒，模型输入不能影响存储路径。
 */
class DocumentGenerationServiceImplTest {

    private DocumentGenerationServiceImpl service;
    private SysFile template;
    private byte[] uploaded;
    private GeneratedDocument inserted;

    @BeforeEach
    void setUp() {
        service = new DocumentGenerationServiceImpl();
        template = new SysFile();
        template.setId(100L);
        template.setGroupId(10L);
        template.setFileName("模板.docx");
        template.setStoragePath("templates/100.docx");

        ReflectionTestUtils.setField(service, "sysFileMapper", proxy(SysFileMapper.class, (m, a) ->
                "selectById".equals(m) ? template : null));
        ReflectionTestUtils.setField(service, "generatedDocumentMapper",
                proxy(GeneratedDocumentMapper.class, (m, a) -> {
                    if ("insert".equals(m)) {
                        inserted = (GeneratedDocument) a[0];
                        inserted.setId(999L);
                        return 1;
                    }
                    return null;
                }));
        ReflectionTestUtils.setField(service, "minioStorageService", minioStub());
    }

    // ---------- 授权 ----------

    @Test
    void rejectsTemplateOutsideVisibleScope() {
        assertThrows(DocumentGenerationException.class,
                () -> service.generate(1L, List.of(999L), request("docx", null)));
    }

    @Test
    void rejectsTemplateWithoutStoragePath() {
        template.setStoragePath(null);
        assertThrows(DocumentGenerationException.class,
                () -> service.generate(1L, List.of(10L), request("docx", null)));
    }

    // ---------- 生成 ----------

    @Test
    void generatesDocxPreservingReferenceText() throws IOException {
        // 只覆盖 index 1（第二个段落），index 0 的标题不应被动
        DocumentGenerateDTO.Content content = new DocumentGenerateDTO.Content();
        DocumentGenerateDTO.ParagraphPatch patch = new DocumentGenerateDTO.ParagraphPatch();
        patch.setIndex(1);
        patch.setText("客户名称：新客户");
        content.getParagraphs().add(patch);

        GeneratedDocumentVO vo = service.generate(1L, List.of(10L), request("docx", content));

        assertNotNull(uploaded);
        assertTrue(uploaded.length > 0);
        assertEquals("docx", vo.getKind());
        assertEquals("生成结果.docx", vo.getFileName());

        // 就地替换的关键证据：未被覆盖的段落原样保留（说明不是从零重建的白纸），
        // 被覆盖的段落替换为新值。两者同时成立才证明"模板 + 数据"生效。
        try (XWPFDocument doc = new XWPFDocument(new ByteArrayInputStream(uploaded))) {
            List<String> texts = doc.getParagraphs().stream()
                    .map(p -> p.getText() == null ? "" : p.getText())
                    .toList();
            assertTrue(texts.contains("模板标题"),
                    "未被覆盖的段落应原样保留，实际: " + texts);
            assertTrue(texts.contains("客户名称：新客户"),
                    "被覆盖的段落应替换为新值，实际: " + texts);
            assertFalse(texts.contains("客户名称：____"),
                    "旧占位文字不应残留，实际: " + texts);
        }
    }

    @Test
    void appendsWhenParagraphIndexOutOfRange() throws IOException {
        // 尽力填充：越界不应失败，也不应丢内容
        DocumentGenerateDTO req = request("docx", contentOf(List.of("追加内容")));
        req.getContent().getParagraphs().get(0).setIndex(9999);

        service.generate(1L, List.of(10L), req);

        try (XWPFDocument doc = new XWPFDocument(new ByteArrayInputStream(uploaded))) {
            String all = doc.getParagraphs().stream()
                    .map(p -> p.getText() == null ? "" : p.getText())
                    .reduce("", (a, b) -> a + "|" + b);
            assertTrue(all.contains("追加内容"), "越界内容应追加而非丢弃，实际: " + all);
        }
    }

    @Test
    void fillsTableRows() throws IOException {
        DocumentGenerateDTO req = request("docx", null);
        DocumentGenerateDTO.TablePatch table = new DocumentGenerateDTO.TablePatch();
        table.setIndex(0);
        table.setRows(List.of(List.of("1", "软件开发")));
        req.getContent().setTables(List.of(table));

        service.generate(1L, List.of(10L), req);

        try (XWPFDocument doc = new XWPFDocument(new ByteArrayInputStream(uploaded))) {
            XWPFTable t = doc.getTables().get(0);
            assertEquals("1", t.getRow(1).getCell(0).getText());
            assertEquals("软件开发", t.getRow(1).getCell(1).getText());
        }
    }

    @Test
    void generatesXlsxAndKeepsFormulas() throws IOException {
        template.setFileName("台账.xlsx");
        template.setStoragePath("templates/100.xlsx");

        DocumentGenerateDTO req = request("xlsx", null);
        DocumentGenerateDTO.TablePatch patch = new DocumentGenerateDTO.TablePatch();
        patch.setIndex(0);
        patch.setRows(List.of(List.of("2月", "500")));
        req.getContent().setTables(List.of(patch));

        service.generate(1L, List.of(10L), req);

        try (XSSFWorkbook wb = new XSSFWorkbook(new ByteArrayInputStream(uploaded))) {
            // 被覆盖的单元格是新值
            assertEquals("2月", wb.getSheetAt(0).getRow(1).getCell(0).getStringCellValue());
            // 未被覆盖的公式单元格仍保留公式（决策 3）
            assertEquals(org.apache.poi.ss.usermodel.CellType.FORMULA,
                    wb.getSheetAt(0).getRow(2).getCell(1).getCellType());
        }
    }

    @Test
    void keepsTemplateHeadersWhenProposalOmitsThem() throws IOException {
        DocumentGenerateDTO req = request("docx", null);
        DocumentGenerateDTO.TablePatch table = new DocumentGenerateDTO.TablePatch();
        table.setIndex(0);
        table.setHeaders(List.of());  // 不提供表头
        table.setRows(List.of(List.of("1", "X")));
        req.getContent().setTables(List.of(table));

        service.generate(1L, List.of(10L), req);

        try (XWPFDocument doc = new XWPFDocument(new ByteArrayInputStream(uploaded))) {
            assertEquals("序号", doc.getTables().get(0).getRow(0).getCell(0).getText(),
                    "未提供表头时应保留模板表头");
        }
    }

    // ---------- 模板格式归一化（回归：.doc 模板曾直接交给 XWPF 而崩溃）----------

    @Test
    void convertsLegacyDocReferenceBeforeGenerating() throws IOException {
        // 回归：库内模板多为 .doc（OLE2），XWPF 只能打开 OOXML。
        // 曾因此抛 OLE2NotOfficeXmlFileException，用户只看到"生成失败"。
        template.setFileName("模板.doc");
        template.setStoragePath("templates/100.doc");
        // 引擎返回一份合法的 docx 作为"转换后的模板"
        ReflectionTestUtils.setField(service, "documentConverter", converterReturning(templateBytes()));
        ReflectionTestUtils.setField(service, "minioStorageService", minioStubWith("OLE2-bytes".getBytes()));

        GeneratedDocumentVO vo = service.generate(1L, List.of(10L), request("docx", null));

        assertEquals("docx", vo.getKind());
        assertNotNull(uploaded, "应产出文件");
    }

    @Test
    void rejectsLegacyReferenceWhenConverterUnavailable() {
        template.setFileName("模板.doc");
        template.setStoragePath("templates/100.doc");
        ReflectionTestUtils.setField(service, "documentConverter", unavailableConverter());
        ReflectionTestUtils.setField(service, "minioStorageService", minioStubWith("OLE2".getBytes()));

        DocumentGenerationException ex = assertThrows(DocumentGenerationException.class,
                () -> service.generate(1L, List.of(10L), request("docx", null)));
        assertTrue(ex.getMessage().contains("转换能力"),
                "应明确说明需要转换能力，实际: " + ex.getMessage());
    }

    @Test
    void skipsConversionWhenReferenceAlreadyMatches() throws IOException {
        // 模板已是 docx：不应调用转换引擎
        template.setFileName("模板.docx");
        ReflectionTestUtils.setField(service, "documentConverter", converterThatMustNotBeCalled());

        service.generate(1L, List.of(10L), request("docx", null));
        assertNotNull(uploaded);
    }

    @Test
    void rejectsMismatchedReferenceKind() {
        // pdf 模板无法作为 docx 模板使用：明确拒绝而非硬转
        template.setFileName("参考.pdf");
        ReflectionTestUtils.setField(service, "documentConverter", converterReturning(new byte[]{1}));

        DocumentGenerationException ex = assertThrows(DocumentGenerationException.class,
                () -> service.generate(1L, List.of(10L), request("docx", null)));
        assertTrue(ex.getMessage().contains("暂不支持"), "实际: " + ex.getMessage());
    }

    /** 引擎桩：返回固定字节。 */
    private com.nevermiss.service.document.DocumentConverter converterReturning(byte[] output) {
        return (com.nevermiss.service.document.DocumentConverter) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{com.nevermiss.service.document.DocumentConverter.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "convert" -> output;
                    case "isAvailable" -> true;
                    case "supportedTargets" -> List.of("pdf", "docx", "xlsx");
                    default -> null;
                });
    }

    private com.nevermiss.service.document.DocumentConverter unavailableConverter() {
        return (com.nevermiss.service.document.DocumentConverter) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{com.nevermiss.service.document.DocumentConverter.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "isAvailable" -> false;
                    case "supportedTargets" -> List.of("pdf", "docx", "xlsx");
                    default -> null;
                });
    }

    /** 若被调用即失败：用于断言"格式匹配时不转换"。 */
    private com.nevermiss.service.document.DocumentConverter converterThatMustNotBeCalled() {
        return (com.nevermiss.service.document.DocumentConverter) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{com.nevermiss.service.document.DocumentConverter.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "convert" -> throw new IllegalStateException(
                            "格式已匹配，不应调用转换引擎");
                    case "isAvailable" -> true;
                    case "supportedTargets" -> List.of("pdf", "docx", "xlsx");
                    default -> null;
                });
    }

    // ---------- 安全 ----------

    @Test
    void replacesAllRunsInMultiRunParagraph() throws IOException {
        // Word 常把一段文字拆成多个 run（不同格式分段）。若只清 runs[1..]，
        // 首个 run 的旧文字会与新值拼接，产生"旧新"混合内容。
        template.setFileName("多run.docx");
        ReflectionTestUtils.setField(service, "minioStorageService", minioStubWith(
                multiRunDocxBytes()));

        DocumentGenerateDTO.Content content = new DocumentGenerateDTO.Content();
        DocumentGenerateDTO.ParagraphPatch patch = new DocumentGenerateDTO.ParagraphPatch();
        patch.setIndex(0);
        patch.setText("已替换");
        content.getParagraphs().add(patch);

        service.generate(1L, List.of(10L), request("docx", content));

        try (XWPFDocument doc = new XWPFDocument(new ByteArrayInputStream(uploaded))) {
            String text = doc.getParagraphs().get(0).getText();
            assertEquals("已替换", text, "多个 run 的段落应被完整替换，不得残留旧文字");
        }
    }

    /** 单个段落含三个 run，模拟真实 Word 文档。 */
    private byte[] multiRunDocxBytes() throws IOException {
        try (XWPFDocument doc = new XWPFDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            org.apache.poi.xwpf.usermodel.XWPFParagraph p = doc.createParagraph();
            p.createRun().setText("客户");
            p.createRun().setText("名称");
            p.createRun().setText("：____");
            doc.write(out);
            return out.toByteArray();
        }
    }

    private MinioStorageService minioStubWith(byte[] templateContent) {
        return (MinioStorageService) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{MinioStorageService.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "download" -> new ByteArrayInputStream(templateContent);
                    case "upload" -> {
                        uploaded = readAll((InputStream) args[1]);
                        yield new ObjectStorageResult("generated/x", "http://x", uploaded.length);
                    }
                    case "generatePresignedGetUrl" -> "http://presigned/x";
                    default -> null;
                });
    }

    @Test
    void sanitizesPathTraversalInFileName() {
        DocumentGenerateDTO req = request("docx", null);
        req.setFileName("../../etc/passwd.docx");

        GeneratedDocumentVO vo = service.generate(1L, List.of(10L), req);

        assertTrue(vo.getFileName().indexOf('/') < 0, "输出名不得含路径分隔符: " + vo.getFileName());
        assertTrue(vo.getFileName().indexOf("..") < 0, "输出名不得含上跳: " + vo.getFileName());
    }

    @Test
    void rejectsUnsupportedOutputKind() {
        assertThrows(DocumentGenerationException.class,
                () -> service.generate(1L, List.of(10L), request("pdf", null)));
    }

    @Test
    void recordsGeneratedDocumentWithSourceType() {
        service.generate(1L, List.of(10L), request("docx", null));

        assertNotNull(inserted);
        assertEquals(Integer.valueOf(GeneratedDocument.SOURCE_GENERATE), inserted.getSourceType());
        assertEquals(Long.valueOf(100L), inserted.getSourceFileId());
        assertEquals(Long.valueOf(1L), inserted.getAccountId());
    }

    @Test
    void fileNameAlwaysCarriesCorrectExtension() {
        DocumentGenerateDTO req = request("docx", null);
        req.setFileName("报告");

        GeneratedDocumentVO vo = service.generate(1L, List.of(10L), req);

        assertTrue(vo.getFileName().endsWith(".docx"), "应补上扩展名: " + vo.getFileName());
    }

    // ---------- 造样本 ----------

    private DocumentGenerateDTO request(String kind, DocumentGenerateDTO.Content content) {
        DocumentGenerateDTO req = new DocumentGenerateDTO();
        req.setReferenceFileId(100L);
        req.setFileName("生成结果." + kind);
        req.setOutputKind(kind);
        req.setContent(content == null ? new DocumentGenerateDTO.Content() : content);
        return req;
    }

    private DocumentGenerateDTO.Content contentOf(List<String> texts) {
        DocumentGenerateDTO.Content c = new DocumentGenerateDTO.Content();
        for (int i = 0; i < texts.size(); i++) {
            DocumentGenerateDTO.ParagraphPatch p = new DocumentGenerateDTO.ParagraphPatch();
            p.setIndex(i);
            p.setText(texts.get(i));
            c.getParagraphs().add(p);
        }
        return c;
    }

    /** 桩：记录上传字节，并返回一个可下载的模板。 */
    private MinioStorageService minioStub() {
        return (MinioStorageService) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{MinioStorageService.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "download" -> new ByteArrayInputStream(templateBytes());
                    case "upload" -> {
                        uploaded = readAll((InputStream) args[1]);
                        yield new ObjectStorageResult("generated/x", "http://x", uploaded.length);
                    }
                    case "generatePresignedGetUrl" -> "http://presigned/x";
                    default -> null;
                });
    }

    private byte[] templateBytes() throws IOException {
        if (template.getFileName().endsWith(".xlsx")) {
            try (XSSFWorkbook wb = new XSSFWorkbook(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
                org.apache.poi.ss.usermodel.Sheet s = wb.createSheet("台账");
                s.createRow(0).createCell(0).setCellValue("月份");
                s.createRow(1).createCell(0).setCellValue("1月");
                // 模板公式：未被提案覆盖的单元格必须保留
                s.createRow(2).createCell(0).setCellValue("合计");
                s.getRow(2).createCell(1).setCellFormula("SUM(B1:B2)");
                wb.write(out);
                return out.toByteArray();
            }
        }
        try (XWPFDocument doc = new XWPFDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            doc.createParagraph().createRun().setText("模板标题");
            doc.createParagraph().createRun().setText("客户名称：____");
            XWPFTable table = doc.createTable(2, 2);
            table.getRow(0).getCell(0).setText("序号");
            table.getRow(0).getCell(1).setText("项目");
            doc.write(out);
            return out.toByteArray();
        }
    }

    private byte[] readAll(InputStream in) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] buf = new byte[4096];
        int n;
        while ((n = in.read(buf)) > 0) {
            out.write(buf, 0, n);
        }
        return out.toByteArray();
    }

    @SuppressWarnings("unchecked")
    private <T> T proxy(Class<T> type, java.util.function.BiFunction<String, Object[], Object> handler) {
        return (T) Proxy.newProxyInstance(getClass().getClassLoader(), new Class<?>[]{type},
                (p, method, args) -> handler.apply(method.getName(), args));
    }
}
