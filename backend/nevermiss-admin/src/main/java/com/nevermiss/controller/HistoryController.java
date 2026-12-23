package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.query.HistoryQuery;
import com.nevermiss.model.vo.ExtractedItemVO;
import com.nevermiss.model.vo.HistoryStatsVO;
import com.nevermiss.model.vo.UserAiDailySummaryVO;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.UserAiDailySummaryService;
import com.nevermiss.service.model.AccountAccessScope;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.LocalDate;
import java.util.Collections;
import java.util.List;

/**
 * 历史页查询入口（见 docs/specs/Summary_History_Page_Design.md）。
 *
 * <p>身份与数据范围一律由后端从 JWT 解析：前端不传 accountId / groupIds，
 * 可见群组由 {@link AccountAccessScopeService} 依据当前主账号得出，避免越权读取。
 */
@Tag(name = "历史记录")
@RestController
@RequestMapping("/history")
public class HistoryController {

    @Autowired
    private GroupService groupService;

    @Autowired
    private AccountAccessScopeService accountAccessScopeService;

    @Autowired
    private UserAiDailySummaryService userAiDailySummaryService;

    @Operation(summary = "分页查询历史条目")
    @GetMapping("/items")
    public Result<PageDTO<ExtractedItemVO>> listItems(HistoryQuery query) {
        query.setGroupIds(resolveMonitoringGroupIds());
        return Result.success(groupService.queryHistoryItems(query));
    }

    @Operation(summary = "查询历史统计（当前筛选范围）")
    @GetMapping("/stats")
    public Result<HistoryStatsVO> getStats(HistoryQuery query) {
        query.setGroupIds(resolveMonitoringGroupIds());
        return Result.success(groupService.queryHistoryStats(query));
    }

    /**
     * 历史页「看回顾」模式：查询日期范围内的每日 AI 摘要。
     *
     * <p>仅返回已生成的摘要；未生成的日期不会出现在结果中，前端据此展示为
     * "无 AI 摘要"并以原始条目继续呈现（见 Spec 7.3）。摘要属可选增强，
     * 不参与权限过滤之外的数据范围计算。
     */
    @Operation(summary = "查询日期范围内的每日 AI 摘要")
    @GetMapping("/summaries")
    public Result<List<UserAiDailySummaryVO>> listSummaries(
            @RequestParam(required = false) String from,
            @RequestParam(required = false) String to) {
        Long accountId = CurrentUserContext.requireAccountId();
        LocalDate toDate = to == null || to.isBlank() ? LocalDate.now() : LocalDate.parse(to);
        LocalDate fromDate = from == null || from.isBlank() ? toDate.minusDays(89) : LocalDate.parse(from);
        return Result.success(userAiDailySummaryService.listSummariesBetween(accountId, fromDate, toDate));
    }

    private List<Long> resolveMonitoringGroupIds() {
        AccountAccessScope scope = accountAccessScopeService.resolveScope(CurrentUserContext.requireAccountId());
        if (scope == null || scope.monitoringGroupIds() == null) {
            return Collections.emptyList();
        }
        return scope.monitoringGroupIds();
    }
}
