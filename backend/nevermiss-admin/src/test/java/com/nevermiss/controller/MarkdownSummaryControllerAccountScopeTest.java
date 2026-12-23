package com.nevermiss.controller;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.security.CurrentUser;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.MarkdownSummaryService;
import com.nevermiss.service.model.AccountAccessScope;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.time.LocalDate;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class MarkdownSummaryControllerAccountScopeTest {

    @AfterEach
    void tearDown() {
        CurrentUserContext.clear();
    }

    @Test
    void listDailySummariesUsesAccountMonitoringGroups() {
        ControllerState state = new ControllerState();
        MarkdownSummaryController controller = controller(state);
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));
        LocalDate date = LocalDate.of(2026, 7, 11);

        controller.listDailySummaries(date);

        assertEquals(900L, state.lastScopeAccountId);
        assertEquals(List.of(10L, 20L), state.lastSummaryGroupIds);
        assertEquals(date, state.lastSummaryDate);
    }

    @Test
    void detailUsesAccountMonitoringGroups() {
        ControllerState state = new ControllerState();
        MarkdownSummaryController controller = controller(state);
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));
        LocalDate date = LocalDate.of(2026, 7, 11);

        controller.getDailySummary(10L, "tenant-a", date);

        assertEquals(900L, state.lastScopeAccountId);
        assertEquals("tenant-a", state.lastDetailTenantId);
        assertEquals(10L, state.lastDetailGroupId);
        assertEquals(date, state.lastDetailDate);
    }

    @Test
    void detailRejectsGroupOutsideAccountMonitoringGroups() {
        ControllerState state = new ControllerState();
        MarkdownSummaryController controller = controller(state);
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));
        LocalDate date = LocalDate.of(2026, 7, 11);

        BusinessException exception = assertThrows(
                BusinessException.class,
                () -> controller.getDailySummary(30L, "tenant-a", date)
        );

        assertEquals(401, exception.getCode());
        assertEquals(900L, state.lastScopeAccountId);
        assertEquals(0, state.detailCallCount);
    }

    private MarkdownSummaryController controller(ControllerState state) {
        MarkdownSummaryController controller = new MarkdownSummaryController();
        ReflectionTestUtils.setField(controller, "markdownSummaryService", markdownSummaryService(state));
        ReflectionTestUtils.setField(controller, "accountAccessScopeService", accountAccessScopeService(state));
        return controller;
    }

    private AccountAccessScopeService accountAccessScopeService(ControllerState state) {
        return accountId -> {
            state.lastScopeAccountId = accountId;
            return new AccountAccessScope(List.of(101L, 102L), List.of(10L, 20L));
        };
    }

    private MarkdownSummaryService markdownSummaryService(ControllerState state) {
        return (MarkdownSummaryService) Proxy.newProxyInstance(
                MarkdownSummaryService.class.getClassLoader(),
                new Class<?>[]{MarkdownSummaryService.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "getDailySummary" -> {
                        state.detailCallCount++;
                        state.lastDetailTenantId = (String) args[0];
                        state.lastDetailGroupId = (Long) args[1];
                        state.lastDetailDate = (LocalDate) args[2];
                        yield null;
                    }
                    case "listDailySummariesByGroupIds" -> {
                        @SuppressWarnings("unchecked")
                        List<Long> groupIds = (List<Long>) args[0];
                        state.lastSummaryGroupIds = groupIds;
                        state.lastSummaryDate = (LocalDate) args[1];
                        yield List.of();
                    }
                    case "toString" -> "MarkdownSummaryServiceFake";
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

    private static class ControllerState {
        private Long lastScopeAccountId;
        private List<Long> lastSummaryGroupIds = List.of();
        private LocalDate lastSummaryDate;
        private int detailCallCount;
        private String lastDetailTenantId;
        private Long lastDetailGroupId;
        private LocalDate lastDetailDate;
    }
}
