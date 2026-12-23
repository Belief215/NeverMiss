package com.nevermiss.service;

import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.vo.GeneratedDocumentVO;

/**
 * 助理生成物的用户侧管理：列表、取下载地址、删除。
 *
 * <p><b>数据隔离（见 {@code docs/specs/Assistant_Document_Generation_v2.md} §6.1）</b>：
 * 生成物按 <b>account_id</b> 隔离，只有创建者本人可见、可下载、可删除。
 * 群文件按 group_id 在群内共享，两者规则不同，因此**不得**用群组可见范围
 * 来放宽生成物的查询——那会让同群其他成员看到别人的生成物。
 *
 * <p>因此本接口的每个方法都以 {@code accountId} 为准，
 * 找不到（或不属于该账号）时一律按「不存在」处理，不回显归属信息。
 */
public interface GeneratedDocumentService {

    /**
     * 列出当前账号的生成物（倒序）。
     *
     * @param accountId 当前主账号——**唯一**的可见性依据
     * @param kind      可选格式过滤（docx/xlsx/pdf）；为空表示不过滤
     */
    PageDTO<GeneratedDocumentVO> list(Long accountId, String kind, int current, int size);

    /**
     * 取某个生成物的下载地址。
     *
     * @throws GeneratedDocumentException 生成物不存在或不属于该账号
     */
    String downloadUrl(Long accountId, Long documentId);

    /**
     * 删除生成物：同时移除 DB 记录与对象存储文件。
     *
     * <p>仅创建者可删。删除是幂等的——重复删除同一 ID 返回成功，
     * 避免用户重复点击时报错。
     *
     * @throws GeneratedDocumentException 生成物不属于该账号
     */
    void delete(Long accountId, Long documentId);
}
