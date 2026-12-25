package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.common.BusinessException;
import com.nevermiss.common.enums.ErrorCodeEnum;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.MarkdownSummaryGenerateDTO;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.model.vo.MarkdownSummaryVO;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.MarkdownSummaryService;
import com.nevermiss.service.model.AccountAccessScope;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.List;
import java.util.Objects;

@RestController
@RequestMapping("/markdown")
public class MarkdownSummaryController {

    @Autowired
    private MarkdownSummaryService markdownSummaryService;
    @Autowired
    private AccountAccessScopeService accountAccessScopeService;
    @Autowired
    private SysGroupMapper sysGroupMapper;

    @GetMapping("/daily")
    public Result<List<MarkdownSummaryVO>> listDailySummaries(
            @RequestParam(value = "date", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date) {
        AccountAccessScope scope = accountAccessScopeService.resolveScope(CurrentUserContext.requireAccountId());
        List<Long> groupIds = scope == null || scope.monitoringGroupIds() == null ? List.of() : scope.monitoringGroupIds();
        return Result.success(markdownSummaryService.listDailySummariesByGroupIds(groupIds, date));
    }

    @GetMapping("/daily/{groupId}")
    public Result<MarkdownSummaryVO> getDailySummary(
            @PathVariable Long groupId,
            @RequestParam(value = "tenantId", required = false) String tenantId,
            @RequestParam(value = "date", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date) {
        String resolvedTenantId = authorizeGroupAndResolveTenant(groupId, tenantId, "无权查看该群组摘要");
        return Result.success(markdownSummaryService.getDailySummary(resolvedTenantId, groupId, date));
    }

    @PostMapping("/daily/generate")
    public Result<MarkdownSummaryVO> generateDailySummary(@RequestBody MarkdownSummaryGenerateDTO request) {
        if (request == null || request.getGroupId() == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "群组 ID 不能为空");
        }
        String resolvedTenantId = authorizeGroupAndResolveTenant(
                request.getGroupId(),
                request.getTenantId(),
                "无权为该群组生成摘要"
        );
        MarkdownSummaryGenerateDTO sanitized = new MarkdownSummaryGenerateDTO();
        sanitized.setGroupId(request.getGroupId());
        sanitized.setTenantId(resolvedTenantId);
        sanitized.setSummaryDate(request.getSummaryDate());
        return Result.success(markdownSummaryService.generateDailySummary(sanitized));
    }

    /**
     * 校验当前登录账号对目标群组的监控权限，并以服务端落库的 {@code sys_group.tenant_id} 为准，
     * 拒绝客户端传入跨租户或越权 groupId/tenantId。
     */
    private String authorizeGroupAndResolveTenant(Long groupId, String requestedTenantId, String deniedMessage) {
        AccountAccessScope scope = accountAccessScopeService.resolveScope(CurrentUserContext.requireAccountId());
        List<Long> allowedGroups = scope == null || scope.monitoringGroupIds() == null ? List.of() : scope.monitoringGroupIds();
        if (groupId == null || !allowedGroups.contains(groupId)) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), deniedMessage);
        }

        SysGroup group = sysGroupMapper == null ? null : sysGroupMapper.selectById(groupId);
        if (group == null || group.getTenantId() == null || group.getTenantId().isBlank()) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), deniedMessage);
        }
        if (requestedTenantId != null
                && !requestedTenantId.isBlank()
                && !Objects.equals(requestedTenantId.trim(), group.getTenantId())) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), deniedMessage);
        }
        return group.getTenantId();
    }
}
