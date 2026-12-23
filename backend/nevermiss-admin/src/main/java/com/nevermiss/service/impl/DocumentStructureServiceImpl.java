package com.nevermiss.service.impl;

import com.nevermiss.model.vo.DocumentStructureVO;
import com.nevermiss.service.DocumentStructureException;
import com.nevermiss.service.DocumentStructureService;
import org.apache.poi.hssf.usermodel.HSSFWorkbook;
import org.apache.poi.hwpf.HWPFDocument;
import org.apache.poi.hwpf.usermodel.Paragraph;
import org.apache.poi.hwpf.usermodel.Range;
import org.apache.poi.hwpf.usermodel.Table;
import org.apache.poi.hwpf.usermodel.TableCell;
import org.apache.poi.hwpf.usermodel.TableRow;
import org.apache.poi.ss.usermodel.Cell;
import org.apache.poi.ss.usermodel.Row;
import org.apache.poi.ss.usermodel.Sheet;
import org.apache.poi.ss.usermodel.Workbook;
import org.apache.poi.xssf.usermodel.XSSFWorkbook;
import org.apache.poi.xwpf.usermodel.XWPFDocument;
import org.apache.poi.xwpf.usermodel.XWPFParagraph;
import org.apache.poi.xwpf.usermodel.XWPFTable;
import org.apache.poi.xwpf.usermodel.XWPFTableCell;
import org.apache.poi.xwpf.usermodel.XWPFTableRow;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/**
 * 文档结构提取实现（Apache POI）。
 *
 * <p>按扩展名分派到四个解析器：docx/xlsx 走 OOXML，doc/xls 走 OLE2。
 *
 * <p>所有解析结果都受 {@link DocumentStructureService} 中的上限约束——
 * 模板正文最终会进入模型 prompt，不设上限会撑爆上下文。
 */
@Service
public class DocumentStructureServiceImpl implements DocumentStructureService {

    private static final Logger log = LoggerFactory.getLogger(DocumentStructureServiceImpl.class);

    @Override
    public DocumentStructureVO extract(String fileId, String fileName, InputStream in) {
        String ext = extensionOf(fileName);
        DocumentStructureVO vo = new DocumentStructureVO();
        vo.setFileId(fileId);
        vo.setFileName(fileName);
        vo.setKind(ext);
        vo.setParagraphs(new ArrayList<>());
        vo.setTables(new ArrayList<>());

        // 字符预算贯穿整份文档：段落与表格共享同一上限
        int[] budget = {MAX_TEMPLATE_CHARS};

        try {
            switch (ext) {
                case "docx" -> extractDocx(in, vo, budget);
                case "xlsx" -> extractXlsx(in, vo, budget);
                case "doc" -> extractDoc(in, vo, budget);
                case "xls" -> extractXls(in, vo, budget);
                default -> throw new DocumentStructureException(
                        "unsupported document type: " + (ext.isEmpty() ? "(none)" : ext));
            }
        } catch (DocumentStructureException e) {
            throw e;
        } catch (Exception e) {
            // 不把 POI 的底层异常直接暴露给上层；但服务端日志需保留根因以便排查
            log.error("document structure extraction failed: fileId={}, name={}", fileId, fileName, e);
            throw new DocumentStructureException("failed to read document structure", e);
        }

        vo.setTruncated(budget[0] <= 0);
        return vo;
    }

    // ---------- docx ----------

    private void extractDocx(InputStream in, DocumentStructureVO vo, int[] budget) throws IOException {
        try (XWPFDocument doc = new XWPFDocument(in)) {
            int index = 0;
            for (XWPFParagraph p : doc.getParagraphs()) {
                String text = safe(p.getText());
                if (text.isEmpty()) {
                    continue;
                }
                vo.getParagraphs().add(paragraph(index++, take(text, budget), styleOf(p)));
            }
            int tableIndex = 0;
            for (XWPFTable t : doc.getTables()) {
                vo.getTables().add(toTableVO(tableIndex++, t.getRows(), budget));
            }
        }
    }

    private String styleOf(XWPFParagraph p) {
        String style = p.getStyle();
        return style == null ? "" : style;
    }

    // ---------- doc ----------

    private void extractDoc(InputStream in, DocumentStructureVO vo, int[] budget) throws IOException {
        try (HWPFDocument doc = new HWPFDocument(in)) {
            Range range = doc.getRange();
            int index = 0;
            for (int i = 0; i < range.numParagraphs(); i++) {
                Paragraph p = range.getParagraph(i);
                // 表格内的段落走表格分支，避免正文重复
                if (p.isInTable()) {
                    continue;
                }
                String text = cleanHwpfText(p.text());
                if (text.isEmpty()) {
                    continue;
                }
                vo.getParagraphs().add(paragraph(index++, take(text, budget), ""));
            }

            // 表格：HWPF 没有"表格总数"接口，且 range.getTable(p) 要求 p 必须是
            // **该表格的第一个段落**，否则抛 IllegalArgumentException。
            // 因此只在"进入表格的边界段落"取表：即前一非表格段落之后的首个表格段落。
            int tableIndex = 0;
            for (int i = 0; i < range.numParagraphs(); i++) {
                Paragraph p = range.getParagraph(i);
                if (!p.isInTable()) {
                    continue;
                }
                // 判断是否为表格首段：前一个段落不在表格内
                boolean isFirstOfTable = i == 0 || !range.getParagraph(i - 1).isInTable();
                if (!isFirstOfTable) {
                    continue;
                }
                Table table = range.getTable(p);
                vo.getTables().add(toTableVOFromHwpf(tableIndex++, table, budget));
            }
        }
    }

    // ---------- xlsx ----------

    private void extractXlsx(InputStream in, DocumentStructureVO vo, int[] budget) throws IOException {
        try (Workbook wb = new XSSFWorkbook(in)) {
            readWorkbook(wb, vo, budget);
        }
    }

    // ---------- xls ----------

    private void extractXls(InputStream in, DocumentStructureVO vo, int[] budget) throws IOException {
        try (Workbook wb = new HSSFWorkbook(in)) {
            readWorkbook(wb, vo, budget);
        }
    }

    /**
     * 电子表格按"每张工作表 = 一个表格"投影到统一结构：
     * 首行为表头，其余为数据行。这样模型只需理解一种表格形态。
     */
    private void readWorkbook(Workbook wb, DocumentStructureVO vo, int[] budget) {
        int tableIndex = 0;
        for (int s = 0; s < wb.getNumberOfSheets(); s++) {
            Sheet sheet = wb.getSheetAt(s);
            List<List<String>> rows = new ArrayList<>();
            int last = sheet.getLastRowNum();
            for (int r = sheet.getFirstRowNum(); r <= last && rows.size() <= MAX_TABLE_ROWS; r++) {
                Row row = sheet.getRow(r);
                if (row == null) {
                    continue;
                }
                List<String> cells = new ArrayList<>();
                for (int c = row.getFirstCellNum(); c >= 0 && c < row.getLastCellNum(); c++) {
                    cells.add(take(cellText(row.getCell(c)), budget));
                }
                if (cells.stream().anyMatch(v -> !v.isEmpty())) {
                    rows.add(cells);
                }
            }
            if (!rows.isEmpty()) {
                vo.getTables().add(tableFromRows(tableIndex++, rows));
            }
        }
    }

    /**
     * 读取单元格的**值**而非公式文本。
     *
     * <p>模型需要看到"数据"而不是 {@code =SUM(A1:A5)}——否则它无法理解表格内容。
     * 公式本身在生成阶段按模板保留（决策 3），与此处读取值并不冲突。
     */
    private String cellText(Cell cell) {
        if (cell == null) {
            return "";
        }
        try {
            return switch (cell.getCellType()) {
                case STRING -> cell.getStringCellValue();
                case NUMERIC -> org.apache.poi.ss.usermodel.DateUtil.isCellDateFormatted(cell)
                        ? cell.getLocalDateTimeCellValue().toLocalDate().toString()
                        : trimNumber(cell.getNumericCellValue());
                case BOOLEAN -> String.valueOf(cell.getBooleanCellValue());
                // 公式：优先取缓存的计算结果；无缓存时退回公式文本，保证不丢信息
                case FORMULA -> formulaText(cell);
                default -> "";
            };
        } catch (Exception e) {
            return "";
        }
    }

    private String formulaText(Cell cell) {
        try {
            org.apache.poi.ss.usermodel.CellType cached = cell.getCachedFormulaResultType();
            if (cached == org.apache.poi.ss.usermodel.CellType.NUMERIC) {
                return trimNumber(cell.getNumericCellValue());
            }
            if (cached == org.apache.poi.ss.usermodel.CellType.STRING) {
                return cell.getStringCellValue();
            }
            if (cached == org.apache.poi.ss.usermodel.CellType.BOOLEAN) {
                return String.valueOf(cell.getBooleanCellValue());
            }
        } catch (Exception ignored) {
            // 无缓存值时退回公式文本
        }
        return cell.getCellFormula();
    }

    private String trimNumber(double v) {
        if (v == Math.floor(v) && !Double.isInfinite(v)) {
            return String.valueOf((long) v);
        }
        return String.valueOf(v);
    }

    // ---------- 统一构造 ----------

    private DocumentStructureVO.ParagraphVO paragraph(int index, String text, String style) {
        DocumentStructureVO.ParagraphVO p = new DocumentStructureVO.ParagraphVO();
        p.setIndex(index);
        p.setText(text);
        p.setStyle(style);
        return p;
    }

    private DocumentStructureVO.TableVO toTableVO(int index, List<XWPFTableRow> rows, int[] budget) {
        List<List<String>> all = new ArrayList<>();
        for (XWPFTableRow row : rows) {
            List<String> cells = new ArrayList<>();
            for (XWPFTableCell cell : row.getTableCells()) {
                cells.add(take(safe(cell.getText()), budget));
            }
            all.add(cells);
        }
        return tableFromRows(index, all);
    }

    private DocumentStructureVO.TableVO toTableVOFromHwpf(int index, Table table, int[] budget) {
        List<List<String>> all = new ArrayList<>();
        for (int r = 0; r < table.numRows() && all.size() <= MAX_TABLE_ROWS; r++) {
            TableRow row = table.getRow(r);
            List<String> cells = new ArrayList<>();
            for (int c = 0; c < row.numCells(); c++) {
                TableCell cell = row.getCell(c);
                String text = safe(cell.text()).replace("\r", "").replace("\u0007", "").trim();
                cells.add(take(text, budget));
            }
            all.add(cells);
        }
        return tableFromRows(index, all);
    }

    private DocumentStructureVO.TableVO tableFromRows(int index, List<List<String>> rows) {
        DocumentStructureVO.TableVO t = new DocumentStructureVO.TableVO();
        t.setIndex(index);
        t.setHeaders(rows.isEmpty() ? List.of() : rows.get(0));
        t.setRows(rows.size() <= 1 ? List.of() : rows.subList(1, rows.size()));
        return t;
    }

    // ---------- 工具 ----------

    private String extensionOf(String fileName) {
        if (fileName == null) {
            return "";
        }
        int dot = fileName.lastIndexOf('.');
        if (dot < 0 || dot == fileName.length() - 1) {
            return "";
        }
        return fileName.substring(dot + 1).toLowerCase(Locale.ROOT);
    }

    private String safe(String v) {
        return v == null ? "" : v;
    }

    /** HWPF 的段落文字带 \r 与单元格结束符 \u0007，需清理后再用。 */
    private String cleanHwpfText(String raw) {
        return safe(raw).replace("\r", "").replace("\u0007", "").trim();
    }

    /** 从共享预算里取一段文字；预算耗尽返回空串并让 truncated 生效。 */
    private String take(String text, int[] budget) {
        if (text == null || text.isEmpty() || budget[0] <= 0) {
            return "";
        }
        String clipped = text.length() > MAX_PARAGRAPH_CHARS ? text.substring(0, MAX_PARAGRAPH_CHARS) : text;
        if (clipped.length() >= budget[0]) {
            String out = clipped.substring(0, budget[0]);
            budget[0] = 0;
            return out;
        }
        budget[0] -= clipped.length();
        return clipped;
    }
}
