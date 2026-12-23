package com.nevermiss.service.impl;

import com.nevermiss.model.entity.GeneratedDocument;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.model.mapper.GeneratedDocumentMapper;
import com.nevermiss.model.mapper.SysFileMapper;
import com.nevermiss.model.vo.GeneratedDocumentVO;
import com.nevermiss.service.DocumentConversionException;
import com.nevermiss.service.MinioStorageService;
import com.nevermiss.service.document.DocumentConverter;
import com.nevermiss.service.model.ObjectStorageResult;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.lang.reflect.Proxy;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 文档转换<b>编排</b>（见 docs/specs/Assistant_Document_Generation.md G4）。
 *
 * <p>引擎（LibreOffice 进程）的行为由
 * {@link com.nevermiss.service.document.LibreOfficeDocumentConverterTest} 覆盖；
 * 此处只验证编排层职责：范围校验、格式白名单、输出校验、存储与落库。
 * 二者分离后，替换转换引擎不会牵动这些断言。
 */
class DocumentConversionServiceImplTest {

    private DocumentConversionServiceImpl service;
    private SysFile source;
    private byte[] uploaded;
    private GeneratedDocument inserted;
    private byte[] engineOutput;

    @BeforeEach
    void setUp() {
        service = new DocumentConversionServiceImpl();
        source = new SysFile();
        source.setId(200L);
        source.setGroupId(10L);
        source.setFileName("模板.doc");
        source.setStoragePath("templates/200.doc");

        engineOutput = "%PDF-1.4\nfake pdf".getBytes();

        ReflectionTestUtils.setField(service, "sysFileMapper", proxy(SysFileMapper.class,
                (m, a) -> "selectById".equals(m) ? source : null));
        ReflectionTestUtils.setField(service, "generatedDocumentMapper", proxy(GeneratedDocumentMapper.class,
                (m, a) -> {
                    if ("insert".equals(m)) {
                        inserted = (GeneratedDocument) a[0];
                        inserted.setId(888L);
                        return 1;
                    }
                    return null;
                }));
        ReflectionTestUtils.setField(service, "minioStorageService", minioStub());
        ReflectionTestUtils.setField(service, "documentConverter", engine());
    }

    /** 假引擎：记录调用参数并返回预设字节。 */
    private DocumentConverter engine() {
        return (DocumentConverter) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{DocumentConverter.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "convert" -> engineOutput;
                    case "supportedTargets" -> List.of("pdf", "docx", "xlsx");
                    case "isAvailable" -> true;
                    default -> null;
                });
    }

    /** 报告不可用的引擎（isAvailable=false）。 */
    private DocumentConverter unavailableEngine() {
        return (DocumentConverter) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{DocumentConverter.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "isAvailable" -> false;
                    case "supportedTargets" -> List.of("pdf", "docx", "xlsx");
                    default -> null;
                });
    }

    private DocumentConverter failingEngine(RuntimeException error) {
        return (DocumentConverter) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{DocumentConverter.class},
                (proxy, method, args) -> {
                    if ("convert".equals(method.getName())) {
                        throw error;
                    }
                    if ("supportedTargets".equals(method.getName())) {
                        return List.of("pdf", "docx", "xlsx");
                    }
                    return true;
                });
    }

    // ---------- 授权与参数 ----------

    @Test
    void rejectsSourceOutsideVisibleScope() {
        assertThrows(DocumentConversionException.class,
                () -> service.convert(1L, List.of(999L), 200L, "pdf"));
    }

    @Test
    void rejectsMissingSourceFile() {
        ReflectionTestUtils.setField(service, "sysFileMapper", proxy(SysFileMapper.class, (m, a) -> null));
        assertThrows(DocumentConversionException.class,
                () -> service.convert(1L, List.of(10L), 200L, "pdf"));
    }

    @Test
    void rejectsUnsupportedTargetBeforeCallingEngine() {
        // 白名单之外的目标格式必须在编排层被拒，不交给引擎
        assertThrows(DocumentConversionException.class,
                () -> service.convert(1L, List.of(10L), 200L, "exe"));
        assertThrows(DocumentConversionException.class,
                () -> service.convert(1L, List.of(10L), 200L, "../../etc/passwd"));
    }

    @Test
    void rejectsSourceWithoutStoragePath() {
        source.setStoragePath(null);
        assertThrows(DocumentConversionException.class,
                () -> service.convert(1L, List.of(10L), 200L, "pdf"));
    }

    @Test
    void rejectsWhenEngineUnavailable() {
        // 引擎不可用（开关关闭或依赖缺失）时应给出明确提示，
        // 而不是把进程层异常透给用户
        ReflectionTestUtils.setField(service, "documentConverter",
                unavailableEngine());

        DocumentConversionException ex = assertThrows(DocumentConversionException.class,
                () -> service.convert(1L, List.of(10L), 200L, "pdf"));
        assertTrue(ex.getMessage().contains("未启用"), "提示应说明能力未启用，实际: " + ex.getMessage());
    }

    // ---------- 转换与落库 ----------

    @Test
    void convertsAndRecordsSourceType() {
        GeneratedDocumentVO vo = service.convert(1L, List.of(10L), 200L, "pdf");

        assertNotNull(uploaded);
        assertEquals("pdf", vo.getKind());
        assertEquals("模板.pdf", vo.getFileName());

        assertNotNull(inserted);
        assertEquals(Integer.valueOf(GeneratedDocument.SOURCE_CONVERT), inserted.getSourceType());
        assertEquals(Long.valueOf(200L), inserted.getSourceFileId());
    }

    @Test
    void outputNameIsDerivedFromSourceAndSanitized() {
        source.setFileName("my report (final).doc");
        GeneratedDocumentVO vo = service.convert(1L, List.of(10L), 200L, "pdf");

        assertTrue(vo.getFileName().endsWith(".pdf"));
        assertTrue(vo.getFileName().indexOf('/') < 0, "不得含路径分隔符: " + vo.getFileName());
        assertTrue(vo.getFileName().indexOf('(') < 0, "非法字符应被替换: " + vo.getFileName());
    }

    // ---------- 输出校验（编排层职责）----------

    @Test
    void rejectsEmptyEngineOutput() {
        engineOutput = new byte[0];
        assertThrows(DocumentConversionException.class,
                () -> service.convert(1L, List.of(10L), 200L, "pdf"));
    }

    @Test
    void rejectsNonPdfWhenPdfRequested() {
        // 引擎返回非 PDF（如错误页）：不得当成功交付
        engineOutput = "<html>error</html>".getBytes();
        assertThrows(DocumentConversionException.class,
                () -> service.convert(1L, List.of(10L), 200L, "pdf"));
    }

    @Test
    void rejectsOversizedOutput() {
        engineOutput = new byte[60 * 1024 * 1024];
        assertThrows(DocumentConversionException.class,
                () -> service.convert(1L, List.of(10L), 200L, "pdf"));
    }

    @Test
    void propagatesEngineFailure() {
        ReflectionTestUtils.setField(service, "documentConverter",
                failingEngine(new DocumentConversionException("转换服务繁忙，请稍后重试")));

        DocumentConversionException ex = assertThrows(DocumentConversionException.class,
                () -> service.convert(1L, List.of(10L), 200L, "pdf"));
        assertTrue(ex.getMessage().contains("繁忙"));
    }

    @Test
    void rejectsEmptySourceBytes() {
        ReflectionTestUtils.setField(service, "minioStorageService", minioStubWith(new byte[0]));
        ReflectionTestUtils.setField(service, "documentConverter",
                failingEngine(new DocumentConversionException("源文件为空")));
        assertThrows(DocumentConversionException.class,
                () -> service.convert(1L, List.of(10L), 200L, "pdf"));
    }

    // ---------- 桩 ----------

    private MinioStorageService minioStub() {
        return minioStubWith("fake doc content".getBytes());
    }

    private MinioStorageService minioStubWith(byte[] content) {
        return (MinioStorageService) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{MinioStorageService.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "download" -> new ByteArrayInputStream(content);
                    case "upload" -> {
                        uploaded = readAll((InputStream) args[1]);
                        yield new ObjectStorageResult("generated/x", "http://x", uploaded.length);
                    }
                    case "generatePresignedGetUrl" -> "http://presigned/x";
                    default -> null;
                });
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
