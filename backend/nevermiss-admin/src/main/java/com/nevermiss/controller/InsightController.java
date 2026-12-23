package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.query.InsightQuery;
import com.nevermiss.model.vo.ExtractedItemVO;
import com.nevermiss.model.vo.InsightContextMessageVO;
import com.nevermiss.model.vo.InsightStatsVO;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.model.AccountAccessScope;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RequestMapping("/insight")
@RestController
public class InsightController {
    @Autowired
    private GroupService groupService;
    @Autowired
    private AccountAccessScopeService accountAccessScopeService;
    @GetMapping("/stats")
    public Result<InsightStatsVO> getStats() {
        List<Long> groupIds = resolveInsightScope().monitoringGroupIds();

        if (groupIds.isEmpty()) {
            return Result.success(new InsightStatsVO(0L,0L,0L));
        }
        //获取这些群组的统计信息
        return Result.success(groupService.getStats(groupIds));

    }
    @GetMapping("/tasks/page")
    public Result<PageDTO<ExtractedItemVO>> getTaskPage(InsightQuery query) {
        query.setUserId(null);
        List<Long> groupIds = resolveInsightScope().monitoringGroupIds();
        if (groupIds.isEmpty()) return Result.success(new PageDTO<>());
        return Result.success(groupService.queryInsightResultList(query,groupIds));
    }

    @GetMapping("/tasks/{id}/context")
    public Result<List<InsightContextMessageVO>> getTaskContext(@PathVariable Long id) {
        AccountAccessScope scope = resolveInsightScope();
        return Result.success(groupService.queryInsightContext(
                id,
                scope.monitoringGroupIds(),
                null,
                scope.platformOpenIds()
        ));
    }

    @PostMapping("/tasks/{id}/archive")
    public Result<Void> archiveTask(@PathVariable Long id) {
        groupService.archiveInsightTask(id, resolveInsightScope().monitoringGroupIds());
        return Result.success();
    }

    private AccountAccessScope resolveInsightScope() {
        return accountAccessScopeService.resolveScope(CurrentUserContext.requireAccountId());
    }
}
