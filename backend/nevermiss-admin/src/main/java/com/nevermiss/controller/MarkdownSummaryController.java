package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.common.BusinessException;
import com.nevermiss.common.enums.ErrorCodeEnum;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.MarkdownSummaryGenerateDTO;
import com.nevermiss.model.vo.MarkdownSummaryVO;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.MarkdownSummaryService;
import com.nevermiss.service.model.AccountAccessScope;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.List;

@RestController
@RequestMapping("/markdown")
public class MarkdownSummaryController {

    @Autowired
    private MarkdownSummaryService markdownSummaryService;
    @Autowired
    private AccountAccessScopeService accountAccessScopeService;

    @GetMapping("/daily")
    public Result<List<MarkdownSummaryVO>> listDailySummaries(
            @RequestParam(value = "date", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date) {
        AccountAccessScope scope = accountAccessScopeService.resolveScope(CurrentUserContext.requireAccountId());
        return Result.success(markdownSummaryService.listDailySummariesByGroupIds(scope.monitoringGroupIds(), date));
    }

    @GetMapping("/daily/{groupId}")
    public Result<MarkdownSummaryVO> getDailySummary(
            @PathVariable Long groupId,
            @RequestParam("tenantId") String tenantId,
            @RequestParam(value = "date", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date) {
        AccountAccessScope scope = accountAccessScopeService.resolveScope(CurrentUserContext.requireAccountId());
        if (!scope.monitoringGroupIds().contains(groupId)) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "无权查看该群组摘要");
        }
        return Result.success(markdownSummaryService.getDailySummary(tenantId, groupId, date));
    }

    @PostMapping("/daily/generate")
    public Result<MarkdownSummaryVO> generateDailySummary(@RequestBody MarkdownSummaryGenerateDTO request) {
        return Result.success(markdownSummaryService.generateDailySummary(request));
    }
}
