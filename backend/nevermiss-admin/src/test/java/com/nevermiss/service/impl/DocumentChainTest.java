package com.nevermiss.service.impl;

import com.nevermiss.model.vo.DocumentStructureVO;
import org.apache.poi.xwpf.usermodel.XWPFDocument;
import org.apache.poi.xwpf.usermodel.XWPFParagraph;
import org.junit.jupiter.api.Test;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 链路闭环：经 LibreOffice 转换得到的 .docx，能否被结构读取与生成复用。
 *
 * <p>这回答了 G3 留下的缺口——库里只有 .doc 模板时，
 * "先转 docx 再按模板生成"这条路是否真的走得通。
 *
 * <p>fixture 为完全虚构的合成样本（由 {@code fixtures/generate-legacy-fixtures.sh}
 * 经 LibreOffice 从合成 {@code legacy-template.doc} 转换而来，可自由再分发），随仓库提交；
 * 缺失时直接失败，避免静默跳过。
 */
class DocumentChainTest {

    private static final Path CONVERTED = Path.of(
            "src/test/resources/fixtures/legacy-template.docx").toAbsolutePath().normalize();

    @Test
    void convertedDocxIsReadableByStructureService() throws Exception {
        byte[] bytes = load();

        DocumentStructureVO vo = new DocumentStructureServiceImpl()
                .extract("f1", "converted.docx", new ByteArrayInputStream(bytes));

        assertFalse(vo.getParagraphs().isEmpty(), "转换产物应可读出段落");
        assertTrue(vo.isTruncated() || vo.getParagraphs().size() > 0);
    }

    @Test
    void convertedDocxSurvivesInPlaceEdit() throws Exception {
        byte[] original = load();

        byte[] edited;
        try (XWPFDocument doc = new XWPFDocument(new ByteArrayInputStream(original));
             ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            List<XWPFParagraph> paragraphs = doc.getParagraphs();
            int tableCountBefore = doc.getTables().size();
            assertFalse(paragraphs.isEmpty());

            var runs = paragraphs.get(0).getRuns();
            if (!runs.isEmpty()) {
                runs.get(0).setText("链路验证标题", 0);
            }
            doc.write(out);
            edited = out.toByteArray();

            // 回读：内容已替换，且模板结构（表格数）未被破坏
            try (XWPFDocument verify = new XWPFDocument(new ByteArrayInputStream(edited))) {
                assertTrue(verify.getParagraphs().get(0).getText().contains("链路验证标题"),
                        "就地替换应生效");
                assertTrue(verify.getTables().size() == tableCountBefore,
                        "就地替换不得破坏模板表格结构");
            }
        }
        assertTrue(edited.length > 0);
    }

    private byte[] load() throws Exception {
        if (!Files.isRegularFile(CONVERTED)) {
            throw new IllegalStateException("缺少转换样本: " + CONVERTED
                    + "；该文件为合成样本，由 LibreOffice 从合成 legacy-template.doc 转换生成并可自由再分发，需随仓库提交");
        }
        return Files.readAllBytes(CONVERTED);
    }
}
