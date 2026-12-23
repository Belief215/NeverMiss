package com.nevermiss.service;

import com.nevermiss.model.vo.DocumentStructureVO;

import java.io.InputStream;

/**
 * 文档结构提取。
 *
 * <p>用途见 {@code docs/specs/Assistant_Document_Generation.md} 6.1：
 * 把用户选定的模板文件解析为结构化摘要，供助理理解模板格式。
 *
 * <p><b>安全约束</b>：
 * <ul>
 *   <li>只读，不修改源文件</li>
 *   <li>格式白名单：docx / xlsx / doc / xls，其余明确拒绝</li>
 *   <li>提取结果受字符上限约束，防 prompt 膨胀</li>
 *   <li>POI 解析前设置 zip 炸弹阈值；不解析外部实体</li>
 * </ul>
 */
public interface DocumentStructureService {

    /** 单次提取的正文总字符上限。 */
    int MAX_TEMPLATE_CHARS = 20000;

    /** 单个表格最多返回的行数。 */
    int MAX_TABLE_ROWS = 200;

    /** 一段文字的最大长度，超出截断。 */
    int MAX_PARAGRAPH_CHARS = 2000;

    /**
     * 从文件流提取结构。
     *
     * @param fileId   文件 ID（回显用）
     * @param fileName 文件名，用于判定格式
     * @param in       文件内容流；调用方负责关闭
     * @return 结构摘要
     * @throws DocumentStructureException 格式不支持或解析失败
     */
    DocumentStructureVO extract(String fileId, String fileName, InputStream in);
}
