package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.common.security.CurrentUser;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.GroupSourceMonitoringUpdateDTO;
import com.nevermiss.model.vo.GroupSourceAuthorizationPlatformVO;
import com.nevermiss.model.vo.GroupSourceListVO;
import com.nevermiss.service.GroupSourcesService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;

import java.lang.reflect.Proxy;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;

class GroupSourcesControllerAccountScopeTest {

    @AfterEach
    void tearDown() {
        CurrentUserContext.clear();
    }

    @Test
    void listSourcesUsesAccountIdFromCurrentUserContext() {
        ServiceState state = new ServiceState();
        GroupSourcesController controller = new GroupSourcesController(groupSourcesService(state));
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        Result<GroupSourceListVO> result = controller.listSources();

        assertEquals(200, result.getCode());
        assertEquals(900L, state.lastAccountId);
    }

    @Test
    void listAuthorizationPlatformsUsesAccountIdFromCurrentUserContext() {
        ServiceState state = new ServiceState();
        GroupSourcesController controller = new GroupSourcesController(groupSourcesService(state));
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        Result<List<GroupSourceAuthorizationPlatformVO>> result = controller.listAuthorizationPlatforms();

        assertEquals(200, result.getCode());
        assertEquals(900L, state.lastAccountId);
        assertEquals(1, result.getData().size());
    }

    @Test
    void updateMonitoringUsesAccountIdFromCurrentUserContext() {
        ServiceState state = new ServiceState();
        GroupSourcesController controller = new GroupSourcesController(groupSourcesService(state));
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));
        GroupSourceMonitoringUpdateDTO request = new GroupSourceMonitoringUpdateDTO();
        request.setPlatformIdentityId(101L);
        request.setMonitoringEnabled(false);

        Result<Void> result = controller.updateMonitoring(501L, request);

        assertEquals(200, result.getCode());
        assertEquals(900L, state.lastAccountId);
        assertEquals(501L, state.lastGroupId);
        assertEquals(101L, state.lastPlatformIdentityId);
        assertEquals(false, state.lastMonitoringEnabled);
    }

    private GroupSourcesService groupSourcesService(ServiceState state) {
        return (GroupSourcesService) Proxy.newProxyInstance(
                GroupSourcesService.class.getClassLoader(),
                new Class<?>[]{GroupSourcesService.class},
                (proxy, method, args) -> {
                    if ("listSources".equals(method.getName())) {
                        state.lastAccountId = (Long) args[0];
                        GroupSourceListVO result = new GroupSourceListVO();
                        result.setPlatformIdentities(List.of());
                        result.setSources(List.of());
                        return result;
                    }
                    if ("listAuthorizationPlatforms".equals(method.getName())) {
                        state.lastAccountId = (Long) args[0];
                        GroupSourceAuthorizationPlatformVO platform = new GroupSourceAuthorizationPlatformVO();
                        platform.setPlatformType(1);
                        platform.setPlatformTypeDesc("飞书");
                        platform.setEnabled(true);
                        return List.of(platform);
                    }
                    if ("updateMonitoring".equals(method.getName())) {
                        state.lastAccountId = (Long) args[0];
                        state.lastGroupId = (Long) args[1];
                        state.lastPlatformIdentityId = (Long) args[2];
                        state.lastMonitoringEnabled = (Boolean) args[3];
                        return null;
                    }
                    if ("toString".equals(method.getName())) {
                        return "GroupSourcesServiceFake";
                    }
                    return defaultValue(method.getReturnType());
                }
        );
    }

    private Object defaultValue(Class<?> returnType) {
        if (!returnType.isPrimitive()) {
            return null;
        }
        if (returnType.equals(boolean.class)) {
            return false;
        }
        if (returnType.equals(char.class)) {
            return '\0';
        }
        return 0;
    }

    private static class ServiceState {
        private Long lastAccountId;
        private Long lastGroupId;
        private Long lastPlatformIdentityId;
        private Boolean lastMonitoringEnabled;
    }
}
