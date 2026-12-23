package com.nevermiss.service;

import com.nevermiss.model.vo.GeneratedDocumentVO;

import java.util.List;

/**
 * 文档格式转换（LibreOffice headless）。
 *
 * <p>用途见 {@code docs/specs/Assistant_Document_Generation.md} G4：把用户选定的
 * 源文件转换为目标格式（如 doc/docx → pdf）。
 *
 * <p><b>安全约束</b>：
 * <ul>
 *   <li>目标格式白名单：pdf / docx / xlsx</li>
 *   <li>源文件必须属于发起账号的可见范围</li>
 *   <li>参数以数组传给进程，不拼接 shell，杜绝命令注入</li>
 *   <li>独立 profile + 并发限流 + 超时 + 临时目录清理</li>
 * </ul>
 */
public interface DocumentConversionService {

    /** 支持的转换目标格式。 */
    List<String> SUPPORTED_TARGETS = List.of("pdf", "docx", "xlsx");

    /**
     * 转换文档。
     *
     * @param accountId    发起账号
     * @param groupIds     可见群组范围
     * @param sourceFileId 源文件 ID（必须在可见范围内）
     * @param targetFormat 目标格式（须在 {@link #SUPPORTED_TARGETS} 内）
     * @return 转换结果，含下载地址
     * @throws DocumentConversionException 转换失败
     */
    GeneratedDocumentVO convert(Long accountId, List<Long> groupIds, Long sourceFileId, String targetFormat);
}
