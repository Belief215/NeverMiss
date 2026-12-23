package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.GroupSourceMonitoringUpdateDTO;
import com.nevermiss.model.vo.GroupSourceAuthorizationPlatformVO;
import com.nevermiss.model.vo.GroupSourceListVO;
import com.nevermiss.service.GroupSourcesService;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@RestController
@RequestMapping("/group-sources")
public class GroupSourcesController {

    private final GroupSourcesService groupSourcesService;

    public GroupSourcesController(GroupSourcesService groupSourcesService) {
        this.groupSourcesService = groupSourcesService;
    }

    @GetMapping
    public Result<GroupSourceListVO> listSources() {
        return Result.success(groupSourcesService.listSources(CurrentUserContext.requireAccountId()));
    }

    @GetMapping("/authorization/platforms")
    public Result<List<GroupSourceAuthorizationPlatformVO>> listAuthorizationPlatforms() {
        return Result.success(groupSourcesService.listAuthorizationPlatforms(CurrentUserContext.requireAccountId()));
    }

    @PatchMapping("/{groupId}/monitoring")
    public Result<Void> updateMonitoring(
            @PathVariable Long groupId,
            @RequestBody GroupSourceMonitoringUpdateDTO request
    ) {
        groupSourcesService.updateMonitoring(
                CurrentUserContext.requireAccountId(),
                groupId,
                request == null ? null : request.getPlatformIdentityId(),
                request == null ? null : request.getMonitoringEnabled()
        );
        return Result.success();
    }
}
