package com.nevermiss.service.impl;

import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.mapper.SysUserGroupRelationMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import com.nevermiss.service.model.AccountAccessScope;
import org.junit.jupiter.api.Test;

import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;

class AccountAccessScopeServiceTest {

    @Test
    void resolvesActivePlatformIdentitiesAndDedupedMonitoringGroups() {
        MapperState state = new MapperState();
        state.users.add(user(101L, 900L, 1));
        state.users.add(user(102L, 900L, 2));
        state.users.add(user(103L, 900L, 0));
        state.users.add(user(201L, 901L, 1));
        state.monitoringGroupsByUserId.put(101L, List.of(1L, 2L));
        state.monitoringGroupsByUserId.put(102L, List.of(2L, 3L));
        state.monitoringGroupsByUserId.put(201L, List.of(9L));

        AccountAccessScope scope = service(state).resolveScope(900L);

        assertEquals(List.of(101L, 102L), scope.platformIdentityIds());
        assertEquals(List.of(1L, 2L, 3L), scope.monitoringGroupIds());
        assertEquals(List.of(101L, 102L), state.lastGroupQueryUserIds);
    }

    @Test
    void returnsEmptyScopeForAccountWithoutActivePlatformIdentities() {
        MapperState state = new MapperState();
        state.users.add(user(101L, 900L, 0));
        state.users.add(user(201L, 901L, 1));

        AccountAccessScope scope = service(state).resolveScope(900L);

        assertEquals(List.of(), scope.platformIdentityIds());
        assertEquals(List.of(), scope.monitoringGroupIds());
        assertEquals(0, state.groupQueryCount);
    }

    @Test
    void returnsEmptyScopeForNullAccountId() {
        MapperState state = new MapperState();

        AccountAccessScope scope = service(state).resolveScope(null);

        assertEquals(List.of(), scope.platformIdentityIds());
        assertEquals(List.of(), scope.monitoringGroupIds());
        assertEquals(0, state.userQueryCount);
        assertEquals(0, state.groupQueryCount);
    }

    private AccountAccessScopeServiceImpl service(MapperState state) {
        return new AccountAccessScopeServiceImpl(userMapper(state), relationMapper(state));
    }

    private SysUserMapper userMapper(MapperState state) {
        return (SysUserMapper) Proxy.newProxyInstance(
                SysUserMapper.class.getClassLoader(),
                new Class<?>[]{SysUserMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectActiveByAccountId" -> {
                        state.userQueryCount++;
                        Long accountId = (Long) args[0];
                        yield state.users.stream()
                                .filter(user -> accountId.equals(user.getAccountId()))
                                .filter(user -> user.getStatus() == null || user.getStatus() != 0)
                                .toList();
                    }
                    case "toString" -> "SysUserMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private SysUserGroupRelationMapper relationMapper(MapperState state) {
        return (SysUserGroupRelationMapper) Proxy.newProxyInstance(
                SysUserGroupRelationMapper.class.getClassLoader(),
                new Class<?>[]{SysUserGroupRelationMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectMonitoringGroupIdsByUserIds" -> {
                        state.groupQueryCount++;
                        @SuppressWarnings("unchecked")
                        List<Long> userIds = (List<Long>) args[0];
                        state.lastGroupQueryUserIds = List.copyOf(userIds);
                        LinkedHashSet<Long> groupIds = new LinkedHashSet<>();
                        for (Long userId : userIds) {
                            groupIds.addAll(state.monitoringGroupsByUserId.getOrDefault(userId, List.of()));
                        }
                        yield List.copyOf(groupIds);
                    }
                    case "toString" -> "SysUserGroupRelationMapperFake";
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

    private SysUser user(Long id, Long accountId, Integer status) {
        SysUser sysUser = new SysUser();
        sysUser.setId(id);
        sysUser.setAccountId(accountId);
        sysUser.setStatus(status);
        return sysUser;
    }

    private static class MapperState {
        private final List<SysUser> users = new ArrayList<>();
        private final Map<Long, List<Long>> monitoringGroupsByUserId = new java.util.HashMap<>();
        private int userQueryCount;
        private int groupQueryCount;
        private List<Long> lastGroupQueryUserIds = List.of();
    }
}
