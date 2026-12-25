package com.nevermiss.service.impl;

import com.nevermiss.common.BusinessException;
import com.nevermiss.model.vo.GroupSourceAuthorizationPlatformVO;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.entity.SysUserGroupRelation;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.model.mapper.SysUserGroupRelationMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import org.junit.jupiter.api.Test;

import java.lang.reflect.Proxy;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class GroupSourcesServiceImplTest {

    @Test
    void listAuthorizationPlatformsReturnsWebhookAndFeishuEnabledAndOthersDisabled() {
        List<GroupSourceAuthorizationPlatformVO> platforms = service(new MapperState())
                .listAuthorizationPlatforms(900L);

        assertEquals(3, platforms.size());
        assertEquals(3, platforms.get(0).getPlatformType());
        assertEquals("Webhook", platforms.get(0).getPlatformTypeDesc());
        assertEquals(true, platforms.get(0).getEnabled());
        assertEquals(1, platforms.get(1).getPlatformType());
        assertEquals("飞书", platforms.get(1).getPlatformTypeDesc());
        assertEquals(true, platforms.get(1).getEnabled());
        assertEquals(2, platforms.get(2).getPlatformType());
        assertEquals(false, platforms.get(2).getEnabled());
        assertEquals("企业微信授权能力待接入", platforms.get(2).getDisabledReason());
    }

    @Test
    void listAuthorizationPlatformsRejectsMissingAccountId() {
        BusinessException exception = assertThrows(
                BusinessException.class,
                () -> service(new MapperState()).listAuthorizationPlatforms(null)
        );

        assertEquals(400, exception.getCode());
    }

    @Test
    void updateMonitoringUpdatesOnlyRequestedIdentityRelation() {
        MapperState state = new MapperState();
        state.users.put(101L, user(101L, 900L, "tenant-a", 1, 1));
        state.users.put(102L, user(102L, 900L, "tenant-a", 1, 1));
        state.groups.put(501L, group(501L, "tenant-a", 1, 1));
        state.relations.put(key(101L, 501L), relation(101L, 501L, 1));
        state.relations.put(key(102L, 501L), relation(102L, 501L, 1));

        service(state).updateMonitoring(900L, 501L, 101L, false);

        assertEquals(101L, state.updatedUserId);
        assertEquals(501L, state.updatedGroupId);
        assertEquals(0, state.updatedMonitoring);
        assertEquals(1, state.updateCount);
    }

    @Test
    void updateMonitoringRejectsIdentityOwnedByOtherAccount() {
        MapperState state = new MapperState();
        state.users.put(101L, user(101L, 901L, "tenant-a", 1, 1));

        BusinessException exception = assertThrows(
                BusinessException.class,
                () -> service(state).updateMonitoring(900L, 501L, 101L, true)
        );

        assertEquals(401, exception.getCode());
        assertEquals(0, state.updateCount);
    }

    @Test
    void updateMonitoringRejectsMissingRelation() {
        MapperState state = new MapperState();
        state.users.put(101L, user(101L, 900L, "tenant-a", 1, 1));
        state.groups.put(501L, group(501L, "tenant-a", 1, 1));

        BusinessException exception = assertThrows(
                BusinessException.class,
                () -> service(state).updateMonitoring(900L, 501L, 101L, true)
        );

        assertEquals(401, exception.getCode());
        assertEquals(0, state.updateCount);
    }

    @Test
    void updateMonitoringRejectsGroupSourceMismatch() {
        MapperState state = new MapperState();
        state.users.put(101L, user(101L, 900L, "tenant-a", 1, 1));
        state.groups.put(501L, group(501L, "tenant-b", 1, 1));
        state.relations.put(key(101L, 501L), relation(101L, 501L, 1));

        BusinessException exception = assertThrows(
                BusinessException.class,
                () -> service(state).updateMonitoring(900L, 501L, 101L, true)
        );

        assertEquals(401, exception.getCode());
        assertEquals(0, state.updateCount);
    }

    private GroupSourcesServiceImpl service(MapperState state) {
        return new GroupSourcesServiceImpl(userMapper(state), relationMapper(state), groupMapper(state));
    }

    private SysUserMapper userMapper(MapperState state) {
        return (SysUserMapper) Proxy.newProxyInstance(
                SysUserMapper.class.getClassLoader(),
                new Class<?>[]{SysUserMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectById" -> state.users.get((Long) args[0]);
                    case "selectActiveByAccountId" -> List.of();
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
                    case "selectByUserAndGroup" -> state.relations.get(key((Long) args[0], (Long) args[1]));
                    case "updateMonitoringStatus" -> {
                        state.updateCount++;
                        state.updatedUserId = (Long) args[0];
                        state.updatedGroupId = (Long) args[1];
                        state.updatedMonitoring = (Integer) args[2];
                        yield state.relations.containsKey(key(state.updatedUserId, state.updatedGroupId)) ? 1 : 0;
                    }
                    case "selectByUserId" -> List.of();
                    case "toString" -> "SysUserGroupRelationMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private SysGroupMapper groupMapper(MapperState state) {
        return (SysGroupMapper) Proxy.newProxyInstance(
                SysGroupMapper.class.getClassLoader(),
                new Class<?>[]{SysGroupMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectById" -> state.groups.get((Long) args[0]);
                    case "toString" -> "SysGroupMapperFake";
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

    private SysUser user(Long id, Long accountId, String tenantId, Integer platformType, Integer status) {
        SysUser user = new SysUser();
        user.setId(id);
        user.setAccountId(accountId);
        user.setTenantId(tenantId);
        user.setPlatformType(platformType);
        user.setStatus(status);
        return user;
    }

    private SysGroup group(Long id, String tenantId, Integer platformType, Integer status) {
        SysGroup group = new SysGroup();
        group.setId(id);
        group.setTenantId(tenantId);
        group.setPlatformType(platformType);
        group.setStatus(status);
        return group;
    }

    private SysUserGroupRelation relation(Long userId, Long groupId, Integer monitoring) {
        SysUserGroupRelation relation = new SysUserGroupRelation();
        relation.setUserId(userId);
        relation.setGroupId(groupId);
        relation.setIsMonitoring(monitoring);
        return relation;
    }

    private static String key(Long userId, Long groupId) {
        return userId + ":" + groupId;
    }

    private static class MapperState {
        private final Map<Long, SysUser> users = new HashMap<>();
        private final Map<Long, SysGroup> groups = new HashMap<>();
        private final Map<String, SysUserGroupRelation> relations = new HashMap<>();
        private int updateCount;
        private Long updatedUserId;
        private Long updatedGroupId;
        private Integer updatedMonitoring;
    }
}
