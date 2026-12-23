package com.nevermiss.controller;

import com.nevermiss.common.security.CurrentUser;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.query.InsightQuery;
import com.nevermiss.model.vo.InsightStatsVO;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.model.AccountAccessScope;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;

class InsightControllerAccountScopeTest {

    @AfterEach
    void tearDown() {
        CurrentUserContext.clear();
    }

    @Test
    void statsUsesAccountMonitoringGroups() {
        GroupServiceState state = new GroupServiceState();
        InsightController controller = controller(state);
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        controller.getStats();

        assertEquals(900L, state.lastScopeAccountId);
        assertEquals(List.of(10L, 20L), state.lastStatsGroupIds);
    }

    @Test
    void taskPageUsesAccountMonitoringGroupsAndClearsRequestUserId() {
        GroupServiceState state = new GroupServiceState();
        InsightController controller = controller(state);
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        InsightQuery query = new InsightQuery();
        query.setUserId(100L);
        controller.getTaskPage(query);

        assertEquals(900L, state.lastScopeAccountId);
        assertEquals(List.of(10L, 20L), state.lastPageGroupIds);
        assertNull(state.lastPageUserId);
    }

    @Test
    void contextUsesAccountMonitoringGroupsAndPlatformOpenIds() {
        GroupServiceState state = new GroupServiceState();
        InsightController controller = controller(state);
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        controller.getTaskContext(300L);

        assertEquals(900L, state.lastScopeAccountId);
        assertEquals(300L, state.lastContextExtractedItemId);
        assertEquals(List.of(10L, 20L), state.lastContextGroupIds);
        assertEquals(List.of("ou_a", "ou_b"), state.lastContextOpenIds);
        assertNull(state.lastContextTenantId);
    }

    @Test
    void archiveUsesAccountMonitoringGroups() {
        GroupServiceState state = new GroupServiceState();
        InsightController controller = controller(state);
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        controller.archiveTask(300L);

        assertEquals(900L, state.lastScopeAccountId);
        assertEquals(300L, state.lastArchiveExtractedItemId);
        assertEquals(List.of(10L, 20L), state.lastArchiveGroupIds);
    }

    private InsightController controller(GroupServiceState state) {
        InsightController controller = new InsightController();
        ReflectionTestUtils.setField(controller, "groupService", groupService(state));
        ReflectionTestUtils.setField(controller, "accountAccessScopeService", accountAccessScopeService(state));
        return controller;
    }

    private AccountAccessScopeService accountAccessScopeService(GroupServiceState state) {
        return accountId -> {
            state.lastScopeAccountId = accountId;
            return new AccountAccessScope(List.of(101L, 102L), List.of(10L, 20L), List.of("ou_a", "ou_b"));
        };
    }

    private GroupService groupService(GroupServiceState state) {
        return (GroupService) Proxy.newProxyInstance(
                GroupService.class.getClassLoader(),
                new Class<?>[]{GroupService.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "getStats" -> {
                        @SuppressWarnings("unchecked")
                        List<Long> groupIds = (List<Long>) args[0];
                        state.lastStatsGroupIds = groupIds;
                        yield new InsightStatsVO(1L, 2L, 3L);
                    }
                    case "queryInsightResultList" -> {
                        InsightQuery query = (InsightQuery) args[0];
                        @SuppressWarnings("unchecked")
                        List<Long> groupIds = (List<Long>) args[1];
                        state.lastPageUserId = query.getUserId();
                        state.lastPageGroupIds = groupIds;
                        yield PageDTO.empty(1L, 10L);
                    }
                    case "queryInsightContext" -> {
                        state.lastContextExtractedItemId = (Long) args[0];
                        @SuppressWarnings("unchecked")
                        List<Long> groupIds = (List<Long>) args[1];
                        state.lastContextGroupIds = groupIds;
                        state.lastContextTenantId = (String) args[2];
                        @SuppressWarnings("unchecked")
                        List<String> openIds = (List<String>) args[3];
                        state.lastContextOpenIds = openIds;
                        yield List.of();
                    }
                    case "archiveInsightTask" -> {
                        state.lastArchiveExtractedItemId = (Long) args[0];
                        @SuppressWarnings("unchecked")
                        List<Long> groupIds = (List<Long>) args[1];
                        state.lastArchiveGroupIds = groupIds;
                        yield null;
                    }
                    case "toString" -> "GroupServiceFake";
                    default -> defaultValue(method.getReturnType());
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

    private static class GroupServiceState {
        private Long lastScopeAccountId;
        private List<Long> lastStatsGroupIds = List.of();
        private Long lastPageUserId;
        private List<Long> lastPageGroupIds = List.of();
        private Long lastContextExtractedItemId;
        private List<Long> lastContextGroupIds = List.of();
        private String lastContextTenantId;
        private List<String> lastContextOpenIds = List.of();
        private Long lastArchiveExtractedItemId;
        private List<Long> lastArchiveGroupIds = List.of();
    }
}
