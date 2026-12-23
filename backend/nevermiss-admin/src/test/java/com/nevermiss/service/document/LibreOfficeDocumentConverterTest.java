package com.nevermiss.service.document;

import com.nevermiss.service.DocumentConversionException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * LibreOffice 转换引擎（见 docs/specs/Assistant_Document_Generation.md G4）。
 *
 * <p>用测试替身驱动<b>真实进程链路</b>：覆盖参数拼装、退出码、缺可执行文件、
 * 无产出与临时目录清理，不要求机器装有 LibreOffice。
 *
 * <p>编排层职责（范围校验、落库、输出校验）由
 * {@link com.nevermiss.service.impl.DocumentConversionServiceImplTest} 覆盖。
 * 两层分离后，替换引擎不会牵动编排断言。
 */
class LibreOfficeDocumentConverterTest {

    /** 必须用绝对路径：实现里 ProcessBuilder.directory(workDir) 会把相对路径解析到临时目录。 */
    private static final Path FIXTURES =
            Path.of("src/test/resources/fixtures").toAbsolutePath().normalize();

    private LibreOfficeDocumentConverter converter;

    @BeforeEach
    void setUp() {
        converter = new LibreOfficeDocumentConverter();
        ReflectionTestUtils.setField(converter, "enabled", true);
        ReflectionTestUtils.setField(converter, "sofficePath",
                FIXTURES.resolve("fake-soffice.sh").toString());
        ReflectionTestUtils.setField(converter, "timeoutSeconds", 30L);
    }

    // ---------- 可用性开关 ----------

    @Test
    void reportsUnavailableWhenDisabled() {
        ReflectionTestUtils.setField(converter, "enabled", false);

        assertFalse(converter.isAvailable(), "开关关闭时应报告不可用");
        // 关闭后仍被调用时必须明确拒绝，而不是静默产出空结果
        assertThrows(DocumentConversionException.class,
                () -> converter.convert("a.doc", "x".getBytes(), "pdf"));
    }

    @Test
    void reportsUnavailableWhenBinaryMissing() {
        ReflectionTestUtils.setField(converter, "sofficePath", "/nonexistent/soffice");
        assertFalse(converter.isAvailable());
    }

    @Test
    void reportsAvailableWithWorkingBinary() {
        assertTrue(converter.isAvailable());
    }

    @Test
    void declaresSupportedTargets() {
        assertEquals(List.of("pdf", "docx", "xlsx"), converter.supportedTargets());
    }

    // ---------- 转换 ----------

    @Test
    void convertsToPdf() {
        byte[] out = converter.convert("模板.doc", "content".getBytes(), "pdf");

        assertTrue(out.length > 0);
        assertEquals("%PDF-", new String(out, 0, Math.min(5, out.length)));
    }

    @Test
    void convertsToDocx() {
        byte[] out = converter.convert("模板.doc", "content".getBytes(), "docx");
        assertTrue(out.length > 0);
    }

    // ---------- 失败路径 ----------

    @Test
    void rejectsUnsupportedTarget() {
        assertThrows(DocumentConversionException.class,
                () -> converter.convert("a.doc", "x".getBytes(), "exe"));
    }

    @Test
    void rejectsEmptySource() {
        assertThrows(DocumentConversionException.class,
                () -> converter.convert("a.doc", new byte[0], "pdf"));
        assertThrows(DocumentConversionException.class,
                () -> converter.convert("a.doc", null, "pdf"));
    }

    @Test
    void failsWhenProcessExitsNonZero() {
        ReflectionTestUtils.setField(converter, "sofficePath", "/bin/false");
        assertThrows(DocumentConversionException.class,
                () -> converter.convert("a.doc", "x".getBytes(), "pdf"));
    }

    @Test
    void failsWhenBinaryMissing() {
        ReflectionTestUtils.setField(converter, "sofficePath", "/nonexistent/soffice");
        assertThrows(DocumentConversionException.class,
                () -> converter.convert("a.doc", "x".getBytes(), "pdf"));
    }

    @Test
    void failsWhenProcessProducesNothing() {
        // 只退出、不产出的"转换器"：必须报错，而不是返回空
        ReflectionTestUtils.setField(converter, "sofficePath", "/bin/true");
        assertThrows(DocumentConversionException.class,
                () -> converter.convert("a.doc", "x".getBytes(), "pdf"));
    }

    @Test
    void cleansUpTempDirectories() throws IOException {
        long before = countTempDirs();
        converter.convert("a.doc", "content".getBytes(), "pdf");
        long after = countTempDirs();

        assertEquals(before, after, "转换后不得残留临时目录");
    }

    private long countTempDirs() throws IOException {
        Path tmp = Path.of(System.getProperty("java.io.tmpdir"));
        try (var s = Files.list(tmp)) {
            return s.filter(p -> p.getFileName().toString().startsWith("doc-conv-")).count();
        }
    }
}
