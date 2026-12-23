package com.nevermiss.service.impl;

import com.nevermiss.model.dto.document.DocumentGenerateDTO;
import com.nevermiss.model.entity.GeneratedDocument;
import com.nevermiss.model.mapper.GeneratedDocumentMapper;
import com.nevermiss.model.mapper.SysFileMapper;
import com.nevermiss.model.vo.GeneratedDocumentVO;
import com.nevermiss.service.DocumentGenerationException;
import com.nevermiss.service.MinioStorageService;
import com.nevermiss.service.model.ObjectStorageResult;
import org.apache.poi.ss.usermodel.Sheet;
import org.apache.poi.ss.usermodel.Workbook;
import org.apache.poi.xssf.usermodel.XSSFWorkbook;
import org.apache.poi.xwpf.usermodel.XWPFDocument;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 从零创建文档（`action = CREATE`）。
 *
 * <p>回归背景（维护者指出的最大硬伤）：此前**没有参考文件就无法生成任何东西**，
 * 用户说"帮我写份周报"只能得到"请先上传模板"。这里固定住新契约：
 *
 * <ol>
 *   <li>不提供参考文件也能生成，且**不查库、不做可见范围校验**（没有来源文件）；</li>
 *   <li>产物必须能**回读打开**——不能让用户拿到打不开的空壳；</li>
 *   <li>空内容被明确拒绝，而不是产出一个空白文件；</li>
 *   <li>模型仍不接触字节：只提交结构化字段，布局由服务端固定渲染。</li>
 * </ol>
 */
class DocumentCreateFromScratchTest {

    private DocumentGenerationServiceImpl service;
    private byte[] uploaded;
    private GeneratedDocument inserted;
    private final List<Long> selectByIdCalls = new ArrayList<>();

    @BeforeEach
    void setUp() {
        service = new DocumentGenerationServiceImpl();
        selectByIdCalls.clear();

        // 从零创建**不应**查询参考文件；这里记录调用以便断言这一点。
        ReflectionTestUtils.setField(service, "sysFileMapper",
                proxy(SysFileMapper.class, (m, a) -> {
                    if ("selectById".equals(m)) {
                        selectByIdCalls.add((Long) a[0]);
                        return null;
                    }
                    return null;
                }));
        ReflectionTestUtils.setField(service, "generatedDocumentMapper",
                proxy(GeneratedDocumentMapper.class, (m, a) -> {
                    if ("insert".equals(m)) {
                        inserted = (GeneratedDocument) a[0];
                        inserted.setId(888L);
                        return 1;
                    }
                    return null;
                }));
        ReflectionTestUtils.setField(service, "minioStorageService", storageStub());
    }

    // ---------- 核心：无参考文件也能创建 ----------

    @Test
    void createsDocxWithoutAnyReferenceFile() throws IOException {
        DocumentGenerateDTO req = createRequest("docx", docxContent());

        GeneratedDocumentVO vo = service.generate(1L, List.of(), req);

        assertNotNull(vo);
        assertEquals("周报.docx", vo.getFileName());
        assertNotNull(uploaded);
        assertTrue(uploaded.length > 0, "必须真的产出了字节");

        // 产物必须能回读打开，而不是一个打不开的空壳。
        try (XWPFDocument doc = new XWPFDocument(new ByteArrayInputStream(uploaded))) {
            String text = String.join("\n",
                    doc.getParagraphs().stream().map(p -> p.getText()).toList());
            assertTrue(text.contains("本周周报"), "标题必须写入，实际: " + text);
            assertTrue(text.contains("本周进展"), "小标题必须写入，实际: " + text);
            assertTrue(text.contains("完成了接口联调。"), "正文必须写入，实际: " + text);
            assertTrue(text.contains("联调通过"), "要点必须写入，实际: " + text);
        }
    }

    @Test
    void createsXlsxWithoutAnyReferenceFile() throws IOException {
        DocumentGenerateDTO req = createRequest("xlsx", xlsxContent());

        service.generate(1L, List.of(), req);

        try (Workbook wb = new XSSFWorkbook(new ByteArrayInputStream(uploaded))) {
            assertEquals(1, wb.getNumberOfSheets());
            Sheet sheet = wb.getSheetAt(0);
            assertEquals("明细", sheet.getSheetName());
            assertEquals("名称", sheet.getRow(0).getCell(0).getStringCellValue());
            assertEquals("接口联调", sheet.getRow(1).getCell(0).getStringCellValue());
            assertEquals("张三", sheet.getRow(1).getCell(1).getStringCellValue());
        }
    }

    /** 从零创建没有来源文件，因此**不应**去查参考文件表。 */
    @Test
    void doesNotLookUpAnyReferenceFile() {
        service.generate(1L, List.of(), createRequest("docx", docxContent()));

        assertTrue(selectByIdCalls.isEmpty(),
                "从零创建不应查询参考文件，实际查询: " + selectByIdCalls);
    }

    /** 账号没有任何可见群组时也必须能创建——这是"从零"的意义所在。 */
    @Test
    void worksEvenWithEmptyGroupScope() {
        service.generate(1L, List.of(), createRequest("docx", docxContent()));
        assertNotNull(inserted, "空群组范围不应阻止从零创建");
    }

    // ---------- 落库字段 ----------

    @Test
    void recordsCreateSourceWithNoGroupOrSourceFile() {
        service.generate(7L, List.of(), createRequest("docx", docxContent()));

        assertEquals(7L, inserted.getAccountId(), "生成物归属创建者账号");
        assertEquals(GeneratedDocument.SOURCE_CREATE, inserted.getSourceType());
        assertNull(inserted.getSourceFileId(), "从零创建没有来源文件");
        assertNull(inserted.getGroupId(),
                "从零创建没有来源群组；groupId 只作溯源，不构成可见性授权");
    }

    // ---------- 空内容必须被拒绝 ----------

    @Test
    void rejectsEmptyDocxInsteadOfProducingBlankFile() {
        DocumentGenerateDTO req = createRequest("docx", emptyContent());
        assertThrows(DocumentGenerationException.class, () -> service.generate(1L, List.of(), req));
    }

    @Test
    void rejectsEmptyXlsxInsteadOfProducingBlankFile() {
        DocumentGenerateDTO req = createRequest("xlsx", emptyContent());
        assertThrows(DocumentGenerationException.class, () -> service.generate(1L, List.of(), req));
    }

    @Test
    void rejectsMissingCreateContent() {
        DocumentGenerateDTO req = createRequest("docx", null);
        assertThrows(DocumentGenerationException.class, () -> service.generate(1L, List.of(), req));
    }

    // ---------- 文件名与工作表名消毒 ----------

    @Test
    void sanitizesFileNameForCreate() {
        DocumentGenerateDTO req = createRequest("docx", docxContent());
        req.setFileName("../../etc/passwd");

        service.generate(1L, List.of(), req);

        assertTrue(inserted.getFileName().indexOf('/') < 0, "不得含路径分隔符");
        assertTrue(inserted.getFileName().indexOf('\\') < 0, "不得含反斜杠");
    }

    /** Excel 不允许 `[]:*?/\` 出现在工作表名里，且上限 31 字符。 */
    @Test
    void sanitizesSheetName() throws IOException {
        DocumentGenerateDTO.CreateContent content = new DocumentGenerateDTO.CreateContent();
        DocumentGenerateDTO.SheetInput sheet = new DocumentGenerateDTO.SheetInput();
        sheet.setName("非法/名字[含]冒号:星号*问号?");
        sheet.getHeaders().add("A");
        content.getSheets().add(sheet);

        service.generate(1L, List.of(), createRequest("xlsx", content));

        try (Workbook wb = new XSSFWorkbook(new ByteArrayInputStream(uploaded))) {
            String name = wb.getSheetName(0);
            for (char bad : new char[]{'[', ']', ':', '*', '?', '/', '\\'}) {
                assertTrue(name.indexOf(bad) < 0, "工作表名不得含 " + bad + "，实际: " + name);
            }
        }
    }

    @Test
    void givesFallbackSheetNameWhenBlank() throws IOException {
        DocumentGenerateDTO.CreateContent content = new DocumentGenerateDTO.CreateContent();
        DocumentGenerateDTO.SheetInput sheet = new DocumentGenerateDTO.SheetInput();
        sheet.setName("   ");
        sheet.getHeaders().add("A");
        content.getSheets().add(sheet);

        service.generate(1L, List.of(), createRequest("xlsx", content));

        try (Workbook wb = new XSSFWorkbook(new ByteArrayInputStream(uploaded))) {
            assertTrue(wb.getSheetName(0).startsWith("Sheet"), "空表名应有默认值");
        }
    }

    // ---------- helpers ----------

    private DocumentGenerateDTO createRequest(String kind, DocumentGenerateDTO.CreateContent content) {
        DocumentGenerateDTO req = new DocumentGenerateDTO();
        req.setAction(DocumentGenerateDTO.Action.CREATE);
        req.setFileName("周报." + kind);
        req.setOutputKind(kind);
        req.setCreateContent(content);
        return req;
    }

    private DocumentGenerateDTO.CreateContent docxContent() {
        DocumentGenerateDTO.CreateContent content = new DocumentGenerateDTO.CreateContent();
        content.setTitle("本周周报");

        DocumentGenerateDTO.SectionInput section = new DocumentGenerateDTO.SectionInput();
        section.setHeading("本周进展");
        section.setBody("完成了接口联调。");
        section.getBullets().add("联调通过");
        content.getSections().add(section);
        return content;
    }

    private DocumentGenerateDTO.CreateContent xlsxContent() {
        DocumentGenerateDTO.CreateContent content = new DocumentGenerateDTO.CreateContent();
        DocumentGenerateDTO.SheetInput sheet = new DocumentGenerateDTO.SheetInput();
        sheet.setName("明细");
        sheet.getHeaders().add("名称");
        sheet.getHeaders().add("负责人");
        sheet.getRows().add(List.of("接口联调", "张三"));
        content.getSheets().add(sheet);
        return content;
    }

    private DocumentGenerateDTO.CreateContent emptyContent() {
        return new DocumentGenerateDTO.CreateContent();
    }

    private MinioStorageService storageStub() {
        return new MinioStorageService() {
            @Override
            public ObjectStorageResult upload(String objectName, InputStream in,
                                              long size, String contentType) {
                try (ByteArrayInputStream bin = (ByteArrayInputStream) in) {
                    uploaded = bin.readAllBytes();
                } catch (IOException e) {
                    throw new RuntimeException(e);
                }
                return new ObjectStorageResult(objectName, null, size);
            }

            @Override
            public boolean objectExists(String storagePath) {
                return true;
            }

            @Override
            public String generatePresignedGetUrl(String storagePath) {
                return "https://minio.test/" + storagePath;
            }

            @Override
            public InputStream download(String storagePath) {
                return new ByteArrayInputStream(uploaded == null ? new byte[0] : uploaded);
            }

            @Override
            public void remove(String storagePath) {
                // not used here
            }
        };
    }

    @SuppressWarnings("unchecked")
    private static <T> T proxy(Class<T> type, java.util.function.BiFunction<String, Object[], Object> handler) {
        return (T) Proxy.newProxyInstance(type.getClassLoader(), new Class<?>[]{type},
                (p, method, args) -> handler.apply(method.getName(), args));
    }
}
