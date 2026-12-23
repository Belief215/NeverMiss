package com.nevermiss.controller;

import com.nevermiss.common.security.CurrentUser;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.query.HomeTodayKeyTaskQuery;
import com.nevermiss.model.query.HomeWorkScheduleQuery;
import com.nevermiss.model.vo.UserAiDailySummaryVO;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.UserAiDailySummaryService;
import com.nevermiss.service.model.AccountAccessScope;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;

class HomeControllerAccountScopeTest {

    @AfterEach
    void tearDown() {
        CurrentUserContext.clear();
    }

    @Test
    void keyTaskUsesAccountMonitoringGroups() {
        GroupServiceState state = new GroupServiceState();
        HomeController controller = controller(state, List.of(10L, 20L));
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        HomeTodayKeyTaskQuery query = new HomeTodayKeyTaskQuery();
        query.setUserId(100L);
        query.setCurrent(1);
        query.setSize(5);
        controller.getExtractedItems(query);

        assertEquals(900L, state.lastScopeAccountId);
        assertEquals(List.of(10L, 20L), state.lastKeyTaskGroupIds);
        assertNull(state.lastKeyTaskUserId);
    }

    @Test
    void workScheduleUsesAccountMonitoringGroups() {
        GroupServiceState state = new GroupServiceState();
        HomeController controller = controller(state, List.of(10L, 20L));
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        HomeWorkScheduleQuery query = new HomeWorkScheduleQuery();
        query.setUserId(100L);
        query.setDate("2026-07");
        controller.getWorkSchedule(query);

        assertEquals(900L, state.lastScopeAccountId);
        assertEquals(List.of(10L, 20L), state.lastScheduleGroupIds);
        assertNull(state.lastScheduleUserId);
    }

    @Test
    void todayFilesUseAccountMonitoringGroups() {
        GroupServiceState state = new GroupServiceState();
        HomeController controller = controller(state, List.of(10L, 20L));
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        HomeTodayKeyTaskQuery query = new HomeTodayKeyTaskQuery();
        query.setUserId(100L);
        controller.getRecentFiles(query);

        assertEquals(900L, state.lastScopeAccountId);
        assertEquals(List.of(10L, 20L), state.lastRecentFileGroupIds);
    }

    @Test
    void downloadFileUsesAccountMonitoringGroups() {
        GroupServiceState state = new GroupServiceState();
        HomeController controller = controller(state, List.of(10L, 20L));
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        controller.downloadFile(300L);

        assertEquals(900L, state.lastScopeAccountId);
        assertEquals(300L, state.lastDownloadFileId);
        assertEquals(List.of(10L, 20L), state.lastDownloadGroupIds);
    }

    @Test
    void resyncFileUsesAccountMonitoringGroups() {
        GroupServiceState state = new GroupServiceState();
        HomeController controller = controller(state, List.of(10L, 20L));
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        controller.resyncFile(300L);

        assertEquals(900L, state.lastScopeAccountId);
        assertEquals(300L, state.lastResyncFileId);
        assertEquals(List.of(10L, 20L), state.lastResyncGroupIds);
    }

    @Test
    void getDailySummaryUsesAccountId() {
        GroupServiceState state = new GroupServiceState();
        HomeController controller = controller(state, List.of(10L, 20L));
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        controller.getDailySummary();

        assertEquals(900L, state.lastDailySummaryAccountId);
    }

    @Test
    void generateDailySummaryUsesAccountMonitoringGroups() {
        GroupServiceState state = new GroupServiceState();
        HomeController controller = controller(state, List.of(10L, 20L));
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));

        controller.generateDailySummary();

        assertEquals(900L, state.lastScopeAccountId);
        assertEquals(900L, state.lastGenerateSummaryAccountId);
        assertEquals(List.of(10L, 20L), state.lastGenerateSummaryGroupIds);
    }

    private HomeController controller(GroupServiceState state, List<Long> monitoringGroupIds) {
        HomeController controller = new HomeController();
        ReflectionTestUtils.setField(controller, "groupService", groupService(state));
        ReflectionTestUtils.setField(controller, "accountAccessScopeService", accountAccessScopeService(state, monitoringGroupIds));
        ReflectionTestUtils.setField(controller, "userAiDailySummaryService", userAiDailySummaryService(state));
        return controller;
    }

    private AccountAccessScopeService accountAccessScopeService(GroupServiceState state, List<Long> monitoringGroupIds) {
        return accountId -> {
            state.lastScopeAccountId = accountId;
            return new AccountAccessScope(List.of(101L, 102L), monitoringGroupIds);
        };
    }

    private GroupService groupService(GroupServiceState state) {
        return (GroupService) Proxy.newProxyInstance(
                GroupService.class.getClassLoader(),
                new Class<?>[]{GroupService.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "queryExtractedItems" -> {
                        HomeTodayKeyTaskQuery query = (HomeTodayKeyTaskQuery) args[0];
                        state.lastKeyTaskUserId = query.getUserId();
                        state.lastKeyTaskGroupIds = query.getGroupIds();
                        yield PageDTO.empty(1L, 5L);
                    }
                    case "queryWorkSchedule" -> {
                        HomeWorkScheduleQuery query = (HomeWorkScheduleQuery) args[0];
                        state.lastScheduleUserId = query.getUserId();
                        state.lastScheduleGroupIds = query.getGroupIds();
                        yield List.of();
                    }
                    case "queryRecentFiles" -> {
                        @SuppressWarnings("unchecked")
                        List<Long> groupIds = (List<Long>) args[0];
                        state.lastRecentFileGroupIds = groupIds;
                        yield List.of();
                    }
                    case "downloadFile" -> {
                        state.lastDownloadFileId = (Long) args[0];
                        @SuppressWarnings("unchecked")
                        List<Long> groupIds = (List<Long>) args[1];
                        state.lastDownloadGroupIds = groupIds;
                        yield "download-url";
                    }
                    case "resyncFile" -> {
                        state.lastResyncFileId = (Long) args[0];
                        @SuppressWarnings("unchecked")
                        List<Long> groupIds = (List<Long>) args[1];
                        state.lastResyncGroupIds = groupIds;
                        yield "resync-url";
                    }
                    case "toString" -> "GroupServiceFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private UserAiDailySummaryService userAiDailySummaryService(GroupServiceState state) {
        return (UserAiDailySummaryService) Proxy.newProxyInstance(
                UserAiDailySummaryService.class.getClassLoader(),
                new Class<?>[]{UserAiDailySummaryService.class},
                (proxy, method, args) -> {
                    if ("getCurrentSummary".equals(method.getName()) && args.length == 2) {
                        state.lastDailySummaryAccountId = (Long) args[0];
                        return new UserAiDailySummaryVO();
                    }
                    if ("generateDailySummary".equals(method.getName()) && args.length == 3 && args[1] instanceof List<?>) {
                        state.lastGenerateSummaryAccountId = (Long) args[0];
                        @SuppressWarnings("unchecked")
                        List<Long> groupIds = (List<Long>) args[1];
                        state.lastGenerateSummaryGroupIds = groupIds;
                        return new UserAiDailySummaryVO();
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

    private static class GroupServiceState {
        private Long lastScopeAccountId;
        private Long lastKeyTaskUserId;
        private Long lastScheduleUserId;
        private List<Long> lastKeyTaskGroupIds = List.of();
        private List<Long> lastScheduleGroupIds = List.of();
        private List<Long> lastRecentFileGroupIds = List.of();
        private Long lastDownloadFileId;
        private Long lastResyncFileId;
        private List<Long> lastDownloadGroupIds = List.of();
        private List<Long> lastResyncGroupIds = List.of();
        private Long lastDailySummaryAccountId;
        private Long lastGenerateSummaryAccountId;
        private List<Long> lastGenerateSummaryGroupIds = List.of();
    }
}
