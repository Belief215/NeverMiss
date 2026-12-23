package com.nevermiss.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.entity.GeneratedDocument;
import com.nevermiss.model.mapper.GeneratedDocumentMapper;
import com.nevermiss.model.vo.GeneratedDocumentVO;
import com.nevermiss.service.GeneratedDocumentException;
import com.nevermiss.service.GeneratedDocumentService;
import com.nevermiss.service.MinioStorageService;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;

import java.util.ArrayList;
import java.util.List;

/**
 * 助理生成物的用户侧管理。
 *
 * <p>可见性**只**由 account_id 决定（见
 * {@code docs/specs/Assistant_Document_Generation_v2.md} §6.1）。
 * 群文件的 group_id 共享语义**不适用于**生成物：即便两个账号在同一个群，
 * 也互不可见对方生成的文档。因此这里的方法签名刻意只收 accountId，
 * 不接受 groupIds——从接口形状上就杜绝了"顺手用群范围放宽"的可能。
 */
@Slf4j
@Service
public class GeneratedDocumentServiceImpl implements GeneratedDocumentService {

    /** 列表分页上限，避免一次拉取过多。 */
    private static final int MAX_PAGE_SIZE = 100;

    @Autowired
    private GeneratedDocumentMapper generatedDocumentMapper;

    @Autowired
    private MinioStorageService minioStorageService;

    @Override
    public PageDTO<GeneratedDocumentVO> list(Long accountId, String kind, int current, int size) {
        if (accountId == null) {
            throw new GeneratedDocumentException("未登录");
        }
        int validCurrent = Math.max(1, current);
        int validSize = Math.max(1, Math.min(size, MAX_PAGE_SIZE));

        LambdaQueryWrapper<GeneratedDocument> query = new LambdaQueryWrapper<>();
        // 隔离的唯一依据：account_id。绝不加入 group_id 条件来放宽可见性。
        query.eq(GeneratedDocument::getAccountId, accountId);
        if (kind != null && !kind.isBlank()) {
            query.eq(GeneratedDocument::getKind, kind.trim().toLowerCase());
        }
        // 先按时间倒序取全量用于计数与分页：生成物数量级小（单账号数十条），
        // 比额外一次 count 查询更简单，也不会出现两次查询口径不一致。
        query.orderByDesc(GeneratedDocument::getCreatedAt);
        List<GeneratedDocument> all = generatedDocumentMapper.selectList(query);

        long total = all.size();
        long pages = (total + validSize - 1) / validSize;
        int from = Math.min((validCurrent - 1) * validSize, all.size());
        int to = Math.min(from + validSize, all.size());

        List<GeneratedDocumentVO> records = new ArrayList<>();
        for (GeneratedDocument row : all.subList(from, to)) {
            records.add(toVO(row));
        }
        return new PageDTO<>((long) validCurrent, (long) validSize, total, pages, records);
    }

    @Override
    public String downloadUrl(Long accountId, Long documentId) {
        GeneratedDocument document = requireOwned(accountId, documentId);
        if (document.getStoragePath() == null || document.getStoragePath().isBlank()) {
            throw new GeneratedDocumentException("文件不存在");
        }
        return minioStorageService.generatePresignedGetUrl(document.getStoragePath());
    }

    @Override
    public void delete(Long accountId, Long documentId) {
        if (accountId == null) {
            throw new GeneratedDocumentException("未登录");
        }
        if (documentId == null) {
            // 没有可删的东西：成功返回。
            return;
        }
        GeneratedDocument document = generatedDocumentMapper.selectById(documentId);
        if (document == null || !accountId.equals(document.getAccountId())) {
            // 不存在，或属于别人——**同样静默成功**，不做任何删除。
            //
            // 这里刻意不抛"文件不存在"：抛出会让「不存在」与「别人的」表现一致，
            // 而「自己的」表现不同，攻击者据此可判定某个 ID 是否真实存在。
            // 静默成功对两种情况一视同仁，既不泄露也天然幂等
            // （用户重复点击删除不会报错）。
            return;
        }

        // 先删存储再删记录：反过来的话，若存储删除失败，记录已消失而文件
        // 成为无人认领的孤儿对象。反序最坏只留下一条指向已删对象的记录，
        // 下次删除会因上面的静默成功而再次"成功"。
        String storagePath = document.getStoragePath();
        if (storagePath != null && !storagePath.isBlank()) {
            minioStorageService.remove(storagePath);
        }
        generatedDocumentMapper.deleteById(document.getId());
    }

    /**
     * 取当前账号名下的生成物。
     *
     * <p>不存在或不属于该账号时**抛出同一个异常**——不区分两者，
     * 否则可用于探测他人生成物的 ID 是否存在。
     */
    private GeneratedDocument requireOwned(Long accountId, Long documentId) {
        if (accountId == null) {
            throw new GeneratedDocumentException("未登录");
        }
        if (documentId == null) {
            throw new GeneratedDocumentException("文件不存在");
        }
        GeneratedDocument document = generatedDocumentMapper.selectById(documentId);
        if (document == null || !accountId.equals(document.getAccountId())) {
            throw new GeneratedDocumentException("文件不存在");
        }
        return document;
    }

    private GeneratedDocumentVO toVO(GeneratedDocument row) {
        GeneratedDocumentVO vo = new GeneratedDocumentVO();
        vo.setId(String.valueOf(row.getId()));
        vo.setFileName(row.getFileName());
        vo.setKind(row.getKind());
        vo.setFileSize(row.getFileSize());
        // 列表不预生成预签名地址：那会对每一条都发一次 MinIO 签名请求，
        // 且地址到期后仍然显示为"可下载"。下载走单独的接口按需换取。
        vo.setDownloadUrl(null);
        return vo;
    }
}
