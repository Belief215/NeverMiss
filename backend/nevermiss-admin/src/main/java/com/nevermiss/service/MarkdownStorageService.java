package com.nevermiss.service;

import com.nevermiss.model.entity.MarkdownFile;

import java.time.LocalDate;
import java.util.List;

public interface MarkdownStorageService {

    Long saveMarkdownFile(MarkdownFile markdownFile);

    MarkdownFile getMarkdownFileById(Long id);

    List<MarkdownFile> getMarkdownFilesByGroupId(Long groupId);

    List<MarkdownFile> getMarkdownFilesByTenantId(String tenantId);

    boolean deleteMarkdownFile(Long id);

    boolean updateMarkdownContent(Long id, String newContent);

    boolean saveMarkdownFiles(List<MarkdownFile> markdownFiles);

    Long upsertDailySummary(MarkdownFile markdownFile, LocalDate summaryDate);

    MarkdownFile getDailySummary(String tenantId, Long groupId, LocalDate summaryDate);

    List<MarkdownFile> listDailySummaries(List<Long> groupIds, LocalDate summaryDate);
}
