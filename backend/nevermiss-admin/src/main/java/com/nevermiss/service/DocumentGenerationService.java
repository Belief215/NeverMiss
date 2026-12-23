package com.nevermiss.service;

import com.nevermiss.model.dto.document.DocumentGenerateDTO;
import com.nevermiss.model.vo.GeneratedDocumentVO;

import java.util.List;

/**
 * 文档生成。
 *
 * <p>用途见 {@code docs/specs/Assistant_Document_Generation.md} G3：
 * 把模型产出的<strong>结构化提案</strong>渲染成真实文件。
 * 副作用全部发生在服务端——模型只有提议权，没有执行权。
 *
 * <p><b>当前支持的模板</b>：{@code .docx} / {@code .xlsx}（占位符注入，原样式保留）。
 * {@code .doc} / {@code .xls} 为 OLE2 二进制、无占位符结构，且 POI 的 HWPF 写入能力
 * 不足以新建文档，因此明确拒绝并提示转换，而不是产出样式全失的假保真文件。
 */
public interface DocumentGenerationService {

    /**
     * 按提案生成文档并落库。
     *
     * @param accountId 发起账号（决定可见范围与归属）
     * @param groupIds  该账号可见群组范围
     * @param request   已通过校验的生成请求
     * @return 生成结果，含下载地址
     * @throws DocumentGenerationException 模板不可用或渲染失败
     */
    GeneratedDocumentVO generate(Long accountId, List<Long> groupIds, DocumentGenerateDTO request);
}
