package com.nevermiss.service;

import com.nevermiss.model.vo.UserAiDailySummaryVO;

import java.time.LocalDate;
import java.util.List;

public interface UserAiDailySummaryService {

    int STATUS_NOT_GENERATED = 0;
    int STATUS_GENERATING = 1;
    int STATUS_GENERATED = 2;
    int STATUS_FAILED = 3;

    UserAiDailySummaryVO getCurrentSummary(Long accountId, LocalDate today);

    /**
     * 历史页：查询指定日期范围内的每日摘要（倒序）。
     *
     * <p>仅返回已存在的摘要行；缺失日期由前端展示为"无 AI 摘要"，
     * 不影响该日期的原始条目（见 Summary_History_Page_Design.md 7.3）。
     */
    List<UserAiDailySummaryVO> listSummariesBetween(Long accountId, LocalDate from, LocalDate to);

    UserAiDailySummaryVO generateDailySummary(Long accountId, List<Long> groupIds, LocalDate summaryDate);

    void markGenerating(String tenantId, Long userId, LocalDate summaryDate);

    void saveGenerated(String tenantId, Long userId, LocalDate summaryDate, String summaryText);

    void saveFailed(String tenantId, Long userId, LocalDate summaryDate, String errorMessage);
}
