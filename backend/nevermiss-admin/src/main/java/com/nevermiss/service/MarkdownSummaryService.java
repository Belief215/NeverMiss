package com.nevermiss.service;

import com.nevermiss.model.dto.MarkdownSummaryGenerateDTO;
import com.nevermiss.model.vo.MarkdownSummaryVO;

import java.time.LocalDate;
import java.util.List;

public interface MarkdownSummaryService {

    MarkdownSummaryVO generateDailySummary(MarkdownSummaryGenerateDTO request);

    MarkdownSummaryVO getDailySummary(String tenantId, Long groupId, LocalDate summaryDate);

    List<MarkdownSummaryVO> listDailySummariesByGroupIds(List<Long> groupIds, LocalDate summaryDate);
}
