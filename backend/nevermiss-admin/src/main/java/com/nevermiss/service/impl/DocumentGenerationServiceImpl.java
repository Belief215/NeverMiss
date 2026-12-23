package com.nevermiss.service.impl;

import com.nevermiss.model.dto.document.DocumentGenerateDTO;
import com.nevermiss.model.entity.GeneratedDocument;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.model.mapper.GeneratedDocumentMapper;
import com.nevermiss.model.mapper.SysFileMapper;
import com.nevermiss.model.vo.GeneratedDocumentVO;
import com.nevermiss.service.DocumentGenerationException;
import com.nevermiss.service.DocumentGenerationService;
import com.nevermiss.service.MinioStorageService;
import com.nevermiss.service.model.ObjectStorageResult;
import org.apache.poi.xwpf.usermodel.XWPFDocument;
import org.apache.poi.xwpf.usermodel.XWPFParagraph;
import org.apache.poi.xwpf.usermodel.XWPFTable;
import org.apache.poi.xwpf.usermodel.XWPFTableCell;
import org.apache.poi.xwpf.usermodel.XWPFTableRow;
import org.apache.poi.ss.usermodel.Cell;
import org.apache.poi.ss.usermodel.Row;
import org.apache.poi.ss.usermodel.Sheet;
import org.apache.poi.ss.usermodel.Workbook;
import org.apache.poi.xssf.usermodel.XSSFWorkbook;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Locale;

/**
 * 文档生成实现（Apache POI）。
 *
 * <p>策略：<b>打开模板副本 → 就地替换内容 → 回读校验 → 上传存储 → 落库</b>。
 * 就地替换意味着模板中的样式、页眉页脚、字体设置原样保留，这是保真度的上限所在
 * （见 Spec 第 9 节）。
 */
@Service
public class DocumentGenerationServiceImpl implements DocumentGenerationService {

    private static final Logger log = LoggerFactory.getLogger(DocumentGenerationServiceImpl.class);

    /** 输出文件大小上限，防止异常内容撑爆存储。 */
    private static final long MAX_OUTPUT_BYTES = 20L * 1024 * 1024;

    @Autowired
    private SysFileMapper sysFileMapper;
    @Autowired
    private GeneratedDocumentMapper generatedDocumentMapper;
    @Autowired
    private MinioStorageService minioStorageService;
    @Autowired
    private com.nevermiss.service.document.DocumentConverter documentConverter;

    @Override
    public GeneratedDocumentVO generate(Long accountId, List<Long> groupIds, DocumentGenerateDTO request) {
        // 从零创建**不需要**参考文件——这正是本次增强的目的：此前每条路径都
        // 强制要求一份模板，用户说"帮我写份周报"时根本无路可走。
        if (request.getAction() == DocumentGenerateDTO.Action.CREATE) {
            return createFromScratch(accountId, request);
        }

        if (request.getReferenceFileId() == null) {
            throw new DocumentGenerationException("缺少参考文件");
        }
        SysFile template = sysFileMapper.selectById(request.getReferenceFileId());
        if (template == null || template.getGroupId() == null
                || groupIds == null || !groupIds.contains(template.getGroupId())) {
            throw new DocumentGenerationException("参考文件不属于当前账号的可见范围");
        }
        if (template.getStoragePath() == null || template.getStoragePath().isBlank()) {
            throw new DocumentGenerationException("参考文件尚未同步到存储");
        }
        if (request.getContent() == null) {
            throw new DocumentGenerationException("缺少填充内容");
        }

        String kind = normalizeKind(request.getOutputKind());
        String fileName = sanitizeFileName(request.getFileName(), kind);
        byte[] output = render(template, kind, request);

        // 回读校验：畸形结构可能"生成成功但文件打不开"，那是最差的用户体验
        verifyReadable(kind, output);

        return store(accountId, template.getGroupId(), GeneratedDocument.SOURCE_GENERATE,
                template.getId(), fileName, kind, output);
    }

    /**
     * 从零创建一份新文档。
     *
     * <p>内容只来自结构化字段（标题 / 段落块 / 工作表），服务端用固定布局渲染。
     * **模型不产出 OOXML 字节**——它没有写能力，这也让输出形状可控、可校验。
     */
    private GeneratedDocumentVO createFromScratch(Long accountId, DocumentGenerateDTO request) {
        DocumentGenerateDTO.CreateContent content = request.getCreateContent();
        if (content == null) {
            throw new DocumentGenerationException("缺少创建内容");
        }

        String kind = normalizeKind(request.getOutputKind());
        boolean empty = switch (kind) {
            case "xlsx" -> content.getSheets() == null || content.getSheets().isEmpty();
            default -> content.getSections() == null || content.getSections().isEmpty();
        };
        if (empty) {
            // 空文档不是"创建成功"：宁可明确拒绝，也不要给用户一个空白文件。
            throw new DocumentGenerationException("创建内容为空");
        }

        String fileName = sanitizeFileName(request.getFileName(), kind);
        byte[] output = switch (kind) {
            case "xlsx" -> buildNewXlsx(content);
            default -> buildNewDocx(content);
        };
        verifyReadable(kind, output);

        // 从零创建没有来源群组：groupId 留空。按 §6.1，groupId 只作溯源、
        // 不构成可见性授权——生成物的可见性始终只看 account_id。
        return store(accountId, null, GeneratedDocument.SOURCE_CREATE,
                null, fileName, kind, output);
    }

    /** 渲染一份新的 .docx：标题 + 段落块（小标题 / 正文 / 要点）。 */
    private byte[] buildNewDocx(DocumentGenerateDTO.CreateContent content) {
        try (XWPFDocument doc = new XWPFDocument();
             ByteArrayOutputStream out = new ByteArrayOutputStream()) {

            String title = content.getTitle() == null ? "" : content.getTitle().trim();
            if (!title.isEmpty()) {
                XWPFParagraph heading = doc.createParagraph();
                heading.setStyle("Title");
                heading.createRun().setText(title);
            }

            for (DocumentGenerateDTO.SectionInput section : safe(content.getSections())) {
                String sub = section.getHeading() == null ? "" : section.getHeading().trim();
                if (!sub.isEmpty()) {
                    XWPFParagraph h = doc.createParagraph();
                    h.setStyle("Heading1");
                    h.createRun().setText(sub);
                }
                String body = section.getBody() == null ? "" : section.getBody();
                if (!body.isBlank()) {
                    for (String line : body.split("\r?\n", -1)) {
                        if (line.isBlank()) continue;
                        doc.createParagraph().createRun().setText(line);
                    }
                }
                for (String bullet : safe(section.getBullets())) {
                    if (bullet == null || bullet.isBlank()) continue;
                    // 用列表项样式而不是手写 "• "：这样 Word 能正确识别为项目符号，
                    // 用户后续编辑时不会把圆点当成正文文字。
                    XWPFParagraph p = doc.createParagraph();
                    p.setStyle("ListParagraph");
                    p.createRun().setText(bullet);
                }
            }

            doc.write(out);
            return out.toByteArray();
        } catch (IOException e) {
            throw new DocumentGenerationException("创建文档失败", e);
        }
    }

    /** 渲染一份新的 .xlsx：每张工作表 = 表头 + 数据行。 */
    private byte[] buildNewXlsx(DocumentGenerateDTO.CreateContent content) {
        try (Workbook wb = new XSSFWorkbook();
             ByteArrayOutputStream out = new ByteArrayOutputStream()) {

            List<DocumentGenerateDTO.SheetInput> sheets = safe(content.getSheets());
            for (int i = 0; i < sheets.size(); i++) {
                DocumentGenerateDTO.SheetInput input = sheets.get(i);
                String name = input.getName() == null ? "" : input.getName().trim();
                Sheet sheet = wb.createSheet(sheetName(name, i));

                int rowIndex = 0;
                List<String> headers = input.getHeaders();
                if (headers != null && !headers.isEmpty()) {
                    writeXlsxRow(sheet, rowIndex++, headers);
                }
                for (List<String> row : safe(input.getRows())) {
                    writeXlsxRow(sheet, rowIndex++, row);
                }
            }

            wb.write(out);
            return out.toByteArray();
        } catch (IOException e) {
            throw new DocumentGenerationException("创建工作簿失败", e);
        }
    }

    /** 工作表名：空名给默认值；Excel 不允许 `[]:*?/\\` 且上限 31 字符。 */
    private String sheetName(String raw, int index) {
        String cleaned = raw.replaceAll("[\\[\\]:*?/\\\\]", "_").trim();
        if (cleaned.isEmpty()) cleaned = "Sheet" + (index + 1);
        return cleaned.length() > 31 ? cleaned.substring(0, 31) : cleaned;
    }

    /** 上传 + 落库 + 组装 VO。生成与从零创建共用，避免两条路径行为分叉。 */
    private GeneratedDocumentVO store(Long accountId, Long groupId, int sourceType,
                                      Long sourceFileId, String fileName, String kind, byte[] output) {
        String objectName = "generated/" + accountId + "/" + System.currentTimeMillis() + "-" + fileName;
        ObjectStorageResult uploaded;
        try (InputStream in = new ByteArrayInputStream(output)) {
            uploaded = minioStorageService.upload(objectName, in, output.length, contentType(kind));
        } catch (IOException e) {
            throw new DocumentGenerationException("保存生成文件失败", e);
        }
        if (uploaded.objectSize() <= 0) {
            throw new DocumentGenerationException("生成文件为空");
        }

        GeneratedDocument entity = new GeneratedDocument();
        entity.setAccountId(accountId);
        entity.setGroupId(groupId);
        entity.setSourceType(sourceType);
        entity.setSourceFileId(sourceFileId);
        entity.setFileName(fileName);
        entity.setKind(kind);
        entity.setStoragePath(uploaded.storagePath());
        entity.setFileSize(uploaded.objectSize());
        entity.setCreatedAt(LocalDateTime.now());
        generatedDocumentMapper.insert(entity);

        GeneratedDocumentVO vo = new GeneratedDocumentVO();
        vo.setId(String.valueOf(entity.getId()));
        vo.setFileName(fileName);
        vo.setKind(kind);
        vo.setFileSize(uploaded.objectSize());
        vo.setDownloadUrl(minioStorageService.generatePresignedGetUrl(uploaded.storagePath()));
        return vo;
    }

    /**
     * 把模板归一化成目标格式的字节。
     *
     * <p>库内模板多为 {@code .doc}（OLE2），而 XWPF/XSSF 只处理 OOXML。
     * 若模板类型与目标不符，先委托转换引擎改写；引擎不可用时给出明确提示，
     * 而不是让 POI 抛出难以理解的 OLE2 异常。
     */
    private byte[] normalizeTemplate(SysFile template, byte[] templateBytes, String kind) {
        String templateKind = extensionOf(template.getFileName());
        if (kind.equals(templateKind)) {
            return templateBytes;
        }

        // 允许的"隐式升级"：doc→docx、xls→xlsx。其余组合直接拒绝，
        // 避免把不相关的格式（如 pdf）当模板硬转。
        boolean convertible = ("doc".equals(templateKind) && "docx".equals(kind))
                || ("xls".equals(templateKind) && "xlsx".equals(kind))
                || ("docx".equals(templateKind) && "docx".equals(kind));
        if (!convertible) {
            throw new DocumentGenerationException(
                    "该参考文件格式暂不支持生成：" + templateKind + " → " + kind);
        }

        if (!documentConverter.isAvailable()) {
            throw new DocumentGenerationException(
                    "参考文件为 " + templateKind + " 格式，需要文档转换能力才能使用；当前部署未启用");
        }

        log.info("normalizing template {} from {} to {}", template.getId(), templateKind, kind);
        return documentConverter.convert(template.getFileName(), templateBytes, kind);
    }

    // ---------- 渲染 ----------

    private byte[] render(SysFile template, String kind, DocumentGenerateDTO request) {
        byte[] templateBytes;
        try (InputStream in = minioStorageService.download(template.getStoragePath())) {
            templateBytes = in.readAllBytes();
        } catch (IOException e) {
            throw new DocumentGenerationException("读取参考文件失败", e);
        }

        // 模板实际格式可能与请求的输出格式不同：库内大量模板是 .doc（OLE2），
        // 而 XWPF 只能打开 OOXML，直接交给它会抛 OLE2NotOfficeXmlFileException。
        // 因此先按模板实际类型归一化（必要时借助转换引擎）。
        byte[] normalized = normalizeTemplate(template, templateBytes, kind);

        try (InputStream in = new ByteArrayInputStream(normalized)) {
            return switch (kind) {
                case "docx" -> renderDocx(in, request);
                case "xlsx" -> renderXlsx(in, request);
                default -> throw new DocumentGenerationException("unsupported output kind: " + kind);
            };
        } catch (DocumentGenerationException e) {
            throw e;
        } catch (Exception e) {
            log.error("document generation failed: templateId={}, kind={}", template.getId(), kind, e);
            throw new DocumentGenerationException("生成文档失败", e);
        }
    }

    /** 段落与表格按 index 就地替换；越界时追加到末尾（决策 4：尽力填充）。 */
    private byte[] renderDocx(InputStream in, DocumentGenerateDTO request) throws IOException {
        try (XWPFDocument doc = new XWPFDocument(in); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            List<XWPFParagraph> paragraphs = doc.getParagraphs();
            for (DocumentGenerateDTO.ParagraphPatch patch : safe(request.getContent().getParagraphs())) {
                int idx = patch.getIndex() == null ? -1 : patch.getIndex();
                String text = patch.getText() == null ? "" : patch.getText();
                if (idx >= 0 && idx < paragraphs.size()) {
                    setParagraphText(paragraphs.get(idx), text);
                } else {
                    // 越界：追加而非丢弃内容
                    doc.createParagraph().createRun().setText(text);
                }
            }

            List<XWPFTable> tables = doc.getTables();
            for (DocumentGenerateDTO.TablePatch patch : safe(request.getContent().getTables())) {
                int idx = patch.getIndex() == null ? -1 : patch.getIndex();
                XWPFTable table = idx >= 0 && idx < tables.size() ? tables.get(idx) : null;
                if (table == null) {
                    continue; // 无对应表格时忽略，不改动模板结构
                }
                fillDocxTable(table, patch);
            }

            doc.write(out);
            return out.toByteArray();
        }
    }

    private void setParagraphText(XWPFParagraph paragraph, String text) {
        // 保留首个 run 的样式，清掉其余 run，避免残留旧文字
        List<org.apache.poi.xwpf.usermodel.XWPFRun> runs = paragraph.getRuns();
        if (runs.isEmpty()) {
            paragraph.createRun().setText(text);
            return;
        }
        for (int i = runs.size() - 1; i >= 1; i--) {
            paragraph.removeRun(i);
        }
        org.apache.poi.xwpf.usermodel.XWPFRun first = runs.get(0);
        // setText(value) 是追加语义，会得到"旧文字新文字"；position 0 才是替换
        first.setText(text, 0);
    }

    private void fillDocxTable(XWPFTable table, DocumentGenerateDTO.TablePatch patch) {
        List<String> headers = patch.getHeaders();
        List<List<String>> rows = patch.getRows();

        // 表头：仅当提案显式提供时覆盖
        if (headers != null && !headers.isEmpty() && !table.getRows().isEmpty()) {
            writeCells(table.getRow(0), headers);
        }
        if (rows == null || rows.isEmpty()) {
            return;
        }

        // 数据行始终从表头之后开始：与 DocumentStructureService 的读取契约一致
        // （headers = 第 0 行，rows = 第 1 行起），保证"读取→填充"往返语义相同。
        int startRow = 1;
        for (int r = 0; r < rows.size(); r++) {
            int targetRow = startRow + r;
            XWPFTableRow row = targetRow < table.getRows().size()
                    ? table.getRow(targetRow)
                    : table.createRow();  // 行不足则补行，尽力填充
            if (row == null) {
                continue;
            }
            writeCells(row, rows.get(r));
        }
    }

    /** 按模板列数截断或补齐，保证不因列数不符而失败。 */
    private void writeCells(XWPFTableRow row, List<String> values) {
        int cells = row.getTableCells().size();
        for (int c = 0; c < cells; c++) {
            String value = values != null && c < values.size() ? values.get(c) : "";
            XWPFTableCell cell = row.getCell(c);
            if (cell == null) {
                continue;
            }
            // 单元格可能含多个段落，保留第一个段落的样式
            List<XWPFParagraph> ps = cell.getParagraphs();
            if (ps.isEmpty()) {
                cell.setText(value == null ? "" : value);
            } else {
                setParagraphText(ps.get(0), value == null ? "" : value);
                for (int i = ps.size() - 1; i >= 1; i--) {
                    cell.removeParagraph(i);
                }
            }
        }
    }

    /** 电子表格按"每张工作表对应一个 TablePatch"投影，首行为表头。 */
    private byte[] renderXlsx(InputStream in, DocumentGenerateDTO request) throws IOException {
        try (Workbook wb = new XSSFWorkbook(in); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            List<DocumentGenerateDTO.TablePatch> patches = safe(request.getContent().getTables());
            for (DocumentGenerateDTO.TablePatch patch : patches) {
                int idx = patch.getIndex() == null ? -1 : patch.getIndex();
                if (idx < 0 || idx >= wb.getNumberOfSheets()) {
                    continue;
                }
                Sheet sheet = wb.getSheetAt(idx);
                List<List<String>> rows = patch.getRows();
                List<String> headers = patch.getHeaders();

                if (headers != null && !headers.isEmpty()) {
                    writeXlsxRow(sheet, 0, headers);
                }
                if (rows == null || rows.isEmpty()) {
                    continue;
                }
                // 同 docx：数据行从表头之后开始，与读取契约一致
                int start = 1;
                for (int r = 0; r < rows.size(); r++) {
                    writeXlsxRow(sheet, start + r, rows.get(r));
                }
            }
            wb.write(out);
            return out.toByteArray();
        }
    }

    /**
     * 只覆盖提案提供的单元格：模板中的公式（未被提案覆盖的单元格）因此得以保留，
     * 符合决策 3「.xlsx 保留公式」。
     */
    private void writeXlsxRow(Sheet sheet, int rowIndex, List<String> values) {
        Row row = sheet.getRow(rowIndex);
        if (row == null) {
            row = sheet.createRow(rowIndex);
        }
        for (int c = 0; c < values.size(); c++) {
            Cell cell = row.getCell(c);
            if (cell == null) {
                cell = row.createCell(c);
            }
            cell.setCellValue(values.get(c) == null ? "" : values.get(c));
        }
    }

    // ---------- 回读校验 ----------

    /** 生成的文档必须能重新打开，否则宁可报错也不给用户一个损坏文件。 */
    private void verifyReadable(String kind, byte[] output) {
        if (output == null || output.length == 0) {
            throw new DocumentGenerationException("生成结果为空");
        }
        if (output.length > MAX_OUTPUT_BYTES) {
            throw new DocumentGenerationException("生成文件超出大小上限");
        }
        try (InputStream in = new ByteArrayInputStream(output)) {
            if ("docx".equals(kind)) {
                try (XWPFDocument ignored = new XWPFDocument(in)) {
                    // 能打开即结构合法
                }
            } else {
                try (Workbook ignored = new XSSFWorkbook(in)) {
                    // 同上
                }
            }
        } catch (Exception e) {
            log.error("generated document is not readable: kind={}", kind, e);
            throw new DocumentGenerationException("生成的文档无法打开", e);
        }
    }

    // ---------- 工具 ----------

    private String extensionOf(String fileName) {
        if (fileName == null) {
            return "";
        }
        int dot = fileName.lastIndexOf('.');
        return dot < 0 || dot == fileName.length() - 1
                ? "" : fileName.substring(dot + 1).toLowerCase(Locale.ROOT);
    }

    private static <T> List<T> safe(List<T> list) {
        return list == null ? List.of() : list;
    }

    private String normalizeKind(String raw) {
        String kind = raw == null ? "" : raw.trim().toLowerCase(Locale.ROOT);
        if (!kind.equals("docx") && !kind.equals("xlsx")) {
            throw new DocumentGenerationException("暂不支持生成该格式：" + raw);
        }
        return kind;
    }

    /**
     * 文件名消毒：去掉路径分隔符与上跳，只保留安全字符。
     * 模型给出的名字不可信，绝不允许影响存储路径。
     */
    private String sanitizeFileName(String raw, String kind) {
        String name = raw == null ? "" : raw.trim();
        name = name.replace("\\", "/");
        int slash = name.lastIndexOf('/');
        if (slash >= 0) {
            name = name.substring(slash + 1);
        }
        name = name.replace("..", "_");
        name = name.replaceAll("[^\\p{IsHan}A-Za-z0-9._-]", "_");
        if (name.isBlank() || name.equals("_")) {
            name = "document";
        }
        if (name.length() > 180) {
            name = name.substring(0, 180);
        }
        if (!name.toLowerCase(Locale.ROOT).endsWith("." + kind)) {
            name = name + "." + kind;
        }
        return name;
    }

    private String contentType(String kind) {
        return "docx".equals(kind)
                ? "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
                : "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
    }
}
