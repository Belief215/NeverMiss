package com.nevermiss.controller;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.security.CurrentUser;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.MarkdownSummaryGenerateDTO;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.MarkdownSummaryService;
import com.nevermiss.service.model.AccountAccessScope;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;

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

    @Test
    void detailRejectsForgedTenantIdAndResolvesAuthoritativeTenantWhenOmitted() {
        ControllerState state = new ControllerState();
        MarkdownSummaryController controller = controller(state);
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));
        LocalDate date = LocalDate.of(2026, 7, 11);

        BusinessException forged = assertThrows(
                BusinessException.class,
                () -> controller.getDailySummary(10L, "tenant-evil", date)
        );
        assertEquals(401, forged.getCode());
        assertEquals(0, state.detailCallCount);

        controller.getDailySummary(10L, null, date);
        assertEquals(1, state.detailCallCount);
        assertEquals("tenant-a", state.lastDetailTenantId);
    }

    @Test
    void generateDailySummaryEnforcesAccountScopeAndAuthoritativeTenant() {
        ControllerState state = new ControllerState();
        MarkdownSummaryController controller = controller(state);
        CurrentUserContext.set(new CurrentUser(900L, "13800138000", 2));
        LocalDate date = LocalDate.of(2026, 7, 11);

        // 合法群组且未传 tenantId 时，自动绑定服务端权威 tenantId
        MarkdownSummaryGenerateDTO validReq = new MarkdownSummaryGenerateDTO();
        validReq.setGroupId(10L);
        validReq.setSummaryDate(date);
        controller.generateDailySummary(validReq);
        assertEquals(1, state.generateCallCount);
        assertEquals(10L, state.lastGenerateDto.getGroupId());
        assertEquals("tenant-a", state.lastGenerateDto.getTenantId());
        assertEquals(date, state.lastGenerateDto.getSummaryDate());

        // 跨账号/跨租户群组 IDOR 必须返回 401
        MarkdownSummaryGenerateDTO crossGroupReq = new MarkdownSummaryGenerateDTO();
        crossGroupReq.setGroupId(30L);
        crossGroupReq.setTenantId("tenant-b");
        BusinessException crossGroupEx = assertThrows(
                BusinessException.class,
                () -> controller.generateDailySummary(crossGroupReq)
        );
        assertEquals(401, crossGroupEx.getCode());
        assertEquals(1, state.generateCallCount);

        // 伪造 tenantId 必须返回 401
        MarkdownSummaryGenerateDTO forgedTenantReq = new MarkdownSummaryGenerateDTO();
        forgedTenantReq.setGroupId(10L);
        forgedTenantReq.setTenantId("tenant-b");
        BusinessException forgedTenantEx = assertThrows(
                BusinessException.class,
                () -> controller.generateDailySummary(forgedTenantReq)
        );
        assertEquals(401, forgedTenantEx.getCode());
        assertEquals(1, state.generateCallCount);

        // 缺失 groupId 返回 400
        BusinessException missingGroupEx = assertThrows(
                BusinessException.class,
                () -> controller.generateDailySummary(new MarkdownSummaryGenerateDTO())
        );
        assertEquals(400, missingGroupEx.getCode());
    }

    @Test
    void generateDailySummaryRejectsUnauthenticatedCaller() {
        ControllerState state = new ControllerState();
        MarkdownSummaryController controller = controller(state);
        MarkdownSummaryGenerateDTO req = new MarkdownSummaryGenerateDTO();
        req.setGroupId(10L);

        BusinessException ex = assertThrows(
                BusinessException.class,
                () -> controller.generateDailySummary(req)
        );
        assertEquals(401, ex.getCode());
        assertEquals(0, state.generateCallCount);
    }

    private MarkdownSummaryController controller(ControllerState state) {
        MarkdownSummaryController controller = new MarkdownSummaryController();
        ReflectionTestUtils.setField(controller, "markdownSummaryService", markdownSummaryService(state));
        ReflectionTestUtils.setField(controller, "accountAccessScopeService", accountAccessScopeService(state));
        ReflectionTestUtils.setField(controller, "sysGroupMapper", sysGroupMapper());
        return controller;
    }

    private SysGroupMapper sysGroupMapper() {
        SysGroup group10 = new SysGroup();
        group10.setId(10L);
        group10.setTenantId("tenant-a");
        SysGroup group20 = new SysGroup();
        group20.setId(20L);
        group20.setTenantId("tenant-a");
        SysGroup group30 = new SysGroup();
        group30.setId(30L);
        group30.setTenantId("tenant-b");
        Map<Long, SysGroup> groups = Map.of(10L, group10, 20L, group20, 30L, group30);
        return (SysGroupMapper) Proxy.newProxyInstance(
                SysGroupMapper.class.getClassLoader(),
                new Class<?>[]{SysGroupMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectById" -> groups.get((Long) args[0]);
                    case "toString" -> "SysGroupMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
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
                    case "generateDailySummary" -> {
                        state.generateCallCount++;
                        state.lastGenerateDto = (MarkdownSummaryGenerateDTO) args[0];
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
        private int generateCallCount;
        private MarkdownSummaryGenerateDTO lastGenerateDto;
    }
}
