package com.nevermiss.service;

import com.nevermiss.model.vo.GroupSourceListVO;
import com.nevermiss.model.vo.GroupSourceAuthorizationPlatformVO;

import java.util.List;

public interface GroupSourcesService {

    GroupSourceListVO listSources(Long accountId);

    List<GroupSourceAuthorizationPlatformVO> listAuthorizationPlatforms(Long accountId);

    void updateMonitoring(Long accountId, Long groupId, Long platformIdentityId, Boolean monitoringEnabled);
}
