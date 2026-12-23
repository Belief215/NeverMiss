package com.nevermiss.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.extension.service.impl.ServiceImpl;
import com.nevermiss.model.entity.MarkdownFile;
import com.nevermiss.model.mapper.MarkdownFileMapper;
import com.nevermiss.service.MarkdownStorageService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

@Service
public class MarkdownStorageServiceImpl extends ServiceImpl<MarkdownFileMapper, MarkdownFile> implements MarkdownStorageService {

    private static final String DAILY_SUMMARY_TEMPLATE = "daily_summary";

    @Autowired
    private MarkdownFileMapper markdownFileMapper;

    @Override
    @Transactional
    public Long saveMarkdownFile(MarkdownFile markdownFile) {
        normalizeMarkdownFile(markdownFile);
        markdownFileMapper.insert(markdownFile);
        return markdownFile.getId();
    }

    @Override
    public MarkdownFile getMarkdownFileById(Long id) {
        return markdownFileMapper.selectById(id);
    }

    @Override
    public List<MarkdownFile> getMarkdownFilesByGroupId(Long groupId) {
        LambdaQueryWrapper<MarkdownFile> queryWrapper = new LambdaQueryWrapper<>();
        queryWrapper.eq(MarkdownFile::getGroupId, groupId)
                .eq(MarkdownFile::getStatus, 0)
                .orderByDesc(MarkdownFile::getUpdatedAt);
        return markdownFileMapper.selectList(queryWrapper);
    }

    @Override
    public List<MarkdownFile> getMarkdownFilesByTenantId(String tenantId) {
        LambdaQueryWrapper<MarkdownFile> queryWrapper = new LambdaQueryWrapper<>();
        queryWrapper.eq(MarkdownFile::getTenantId, tenantId)
                .eq(MarkdownFile::getStatus, 0)
                .orderByDesc(MarkdownFile::getUpdatedAt);
        return markdownFileMapper.selectList(queryWrapper);
    }

    @Override
    @Transactional
    public boolean deleteMarkdownFile(Long id) {
        MarkdownFile markdownFile = markdownFileMapper.selectById(id);
        if (markdownFile == null) {
            return false;
        }
        markdownFile.setStatus(1);
        markdownFile.setUpdatedAt(LocalDateTime.now());
        markdownFileMapper.updateById(markdownFile);
        return true;
    }

    @Override
    @Transactional
    public boolean updateMarkdownContent(Long id, String newContent) {
        MarkdownFile markdownFile = markdownFileMapper.selectById(id);
        if (markdownFile == null) {
            return false;
        }
        markdownFile.setContent(newContent);
        markdownFile.setFileSize((long) newContent.getBytes(StandardCharsets.UTF_8).length);
        markdownFile.setFileHash(calculateFileHash(newContent));
        markdownFile.setUpdatedAt(LocalDateTime.now());
        markdownFileMapper.updateById(markdownFile);
        return true;
    }

    @Override
    @Transactional
    public boolean saveMarkdownFiles(List<MarkdownFile> markdownFiles) {
        for (MarkdownFile file : markdownFiles) {
            saveMarkdownFile(file);
        }
        return true;
    }

    @Override
    @Transactional
    public Long upsertDailySummary(MarkdownFile markdownFile, LocalDate summaryDate) {
        String summaryDateStr = summaryDate.toString();
        markdownFile.setTemplateType(DAILY_SUMMARY_TEMPLATE);
        markdownFile.setTags(buildSummaryTags(markdownFile.getTags(), summaryDateStr));

        MarkdownFile existing = markdownFileMapper.selectDailySummary(
                markdownFile.getTenantId(),
                markdownFile.getGroupId(),
                summaryDateStr
        );

        if (existing != null) {
            existing.setContent(markdownFile.getContent());
            existing.setSourceMessageIds(markdownFile.getSourceMessageIds());
            existing.setDescription(markdownFile.getDescription());
            existing.setFileName(markdownFile.getFileName());
            existing.setFilePath(markdownFile.getFilePath());
            existing.setFileExtension(markdownFile.getFileExtension());
            existing.setFileSize((long) markdownFile.getContent().getBytes(StandardCharsets.UTF_8).length);
            existing.setFileHash(calculateFileHash(markdownFile.getContent()));
            existing.setUpdatedAt(LocalDateTime.now());
            markdownFileMapper.updateById(existing);
            return existing.getId();
        }

        return saveMarkdownFile(markdownFile);
    }

    @Override
    public MarkdownFile getDailySummary(String tenantId, Long groupId, LocalDate summaryDate) {
        return markdownFileMapper.selectDailySummary(tenantId, groupId, summaryDate.toString());
    }

    @Override
    public List<MarkdownFile> listDailySummaries(List<Long> groupIds, LocalDate summaryDate) {
        if (groupIds == null || groupIds.isEmpty()) {
            return new ArrayList<>();
        }

        List<MarkdownFile> rows = markdownFileMapper.selectDailySummariesByGroupIds(groupIds, summaryDate.toString());
        Map<Long, MarkdownFile> latestByGroup = new LinkedHashMap<>();
        for (MarkdownFile row : rows) {
            latestByGroup.putIfAbsent(row.getGroupId(), row);
        }
        return new ArrayList<>(latestByGroup.values());
    }

    private void normalizeMarkdownFile(MarkdownFile markdownFile) {
        if (markdownFile.getStatus() == null) {
            markdownFile.setStatus(0);
        }
        if (markdownFile.getIsTemplate() == null) {
            markdownFile.setIsTemplate(false);
        }
        if (markdownFile.getCreatedAt() == null) {
            markdownFile.setCreatedAt(LocalDateTime.now());
        }
        if (markdownFile.getUpdatedAt() == null) {
            markdownFile.setUpdatedAt(LocalDateTime.now());
        }
        if (markdownFile.getFileExtension() == null || markdownFile.getFileExtension().isBlank()) {
            markdownFile.setFileExtension(".md");
        }
        if (markdownFile.getFileSize() == null && markdownFile.getContent() != null) {
            markdownFile.setFileSize((long) markdownFile.getContent().getBytes(StandardCharsets.UTF_8).length);
        }
        if (markdownFile.getFileHash() == null && markdownFile.getContent() != null) {
            markdownFile.setFileHash(calculateFileHash(markdownFile.getContent()));
        }
    }

    private String buildSummaryTags(String originalTags, String summaryDate) {
        String baseTag = "daily-summary,date:" + summaryDate;
        if (originalTags == null || originalTags.isBlank()) {
            return baseTag;
        }
        if (originalTags.contains("date:" + summaryDate)) {
            return originalTags;
        }
        return originalTags + "," + baseTag;
    }

    private String calculateFileHash(String content) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] hash = digest.digest(content.getBytes(StandardCharsets.UTF_8));
            StringBuilder builder = new StringBuilder(hash.length * 2);
            for (byte b : hash) {
                builder.append(String.format("%02x", b));
            }
            return builder.toString();
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256 not available", e);
        }
    }
}
