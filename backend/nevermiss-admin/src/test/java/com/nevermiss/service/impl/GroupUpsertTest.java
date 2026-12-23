package com.nevermiss.service.impl;

import com.nevermiss.model.dto.GroupCreateDTO;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.mapper.SysGroupMapper;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.InvocationHandler;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;

/**
 * 群组同步的幂等写入。
 *
 * <p>回归背景：`sys_group` 上有 `uk_platform_chatid(platform_type, open_chat_id)`
 * 唯一键，而 `createGroup` 是**无条件 INSERT**。机器人重复进群、或为补齐群主信息
 * 重新拉取同一个群时，都会直接撞键——同步失败，群主信息也就永远补不上。
 * 因此同步路径必须走 `upsertGroup`。
 *
 * <p>断言落在**真正执行的写操作**（insert / updateById）与**写入的字段**上：
 * 只断言"方法返回了 ID"无法区分 insert 与 update。
 */
class GroupUpsertTest {

    /** 记录实际发生的写操作。 */
    private static final class MapperSpy implements InvocationHandler {
        SysGroup existing;
        final List<SysGroup> inserted = new ArrayList<>();
        final List<SysGroup> updated = new ArrayList<>();

        @Override
        public Object invoke(Object proxy, Method method, Object[] args) {
            switch (method.getName()) {
                case "selectByPlatformAndChatId":
                    return existing;
                case "insert":
                    inserted.add((SysGroup) args[0]);
                    // 模拟 MyBatis-Plus 回填主键
                    ((SysGroup) args[0]).setId(999L);
                    return 1;
                case "updateById":
                    updated.add((SysGroup) args[0]);
                    return 1;
                default:
                    throw new UnsupportedOperationException(method.getName());
            }
        }

        SysGroupMapper asMapper() {
            return (SysGroupMapper) Proxy.newProxyInstance(
                    SysGroupMapper.class.getClassLoader(),
                    new Class<?>[]{SysGroupMapper.class},
                    this);
        }
    }

    private GroupServiceImpl service(MapperSpy spy) {
        GroupServiceImpl service = new GroupServiceImpl();
        ReflectionTestUtils.setField(service, "sysGroupMapper", spy.asMapper());
        return service;
    }

    private GroupCreateDTO dto(String ownerId, String ownerName) {
        GroupCreateDTO dto = new GroupCreateDTO();
        dto.setTenantId("tenant_1");
        dto.setPlatformType(1);
        dto.setOpenChatId("oc_1");
        dto.setName("产品研发组");
        dto.setMemberCount(42);
        dto.setAvatarUrl("https://example.com/a.png");
        dto.setOwnerId(ownerId);
        dto.setOwnerName(ownerName);
        dto.setStatus(1);
        return dto;
    }

    @Test
    void insertsWhenGroupDoesNotExistYet() {
        MapperSpy spy = new MapperSpy();
        spy.existing = null;

        Long id = service(spy).upsertGroup(dto("ou_owner", "张三"));

        assertEquals(1, spy.inserted.size(), "首次同步必须走 insert");
        assertEquals(0, spy.updated.size(), "不存在时不应有 update");
        assertEquals(999L, id);
        assertEquals("ou_owner", spy.inserted.get(0).getOwnerId());
        assertEquals("张三", spy.inserted.get(0).getOwnerName());
    }

    /**
     * 核心回归：已存在时必须 update，绝不能再次 insert——那会撞唯一键。
     */
    @Test
    void updatesInsteadOfInsertingWhenGroupAlreadyExists() {
        MapperSpy spy = new MapperSpy();
        SysGroup existing = new SysGroup();
        existing.setId(555L);
        spy.existing = existing;

        Long id = service(spy).upsertGroup(dto("ou_owner", "李四"));

        assertEquals(0, spy.inserted.size(), "已存在的群绝不能再次 INSERT（会撞唯一键）");
        assertEquals(1, spy.updated.size(), "必须走 update");
        assertEquals(555L, id, "必须返回原有群 ID，而不是新建一个");
        assertEquals(555L, spy.updated.get(0).getId());
    }

    @Test
    void updateCarriesOwnerFieldsSoBackfillWorks() {
        MapperSpy spy = new MapperSpy();
        SysGroup existing = new SysGroup();
        existing.setId(555L);
        spy.existing = existing;

        service(spy).upsertGroup(dto("ou_new_owner", "王五"));

        SysGroup update = spy.updated.get(0);
        assertEquals("ou_new_owner", update.getOwnerId(), "群主回填依赖该字段被更新");
        assertEquals("王五", update.getOwnerName());
    }

    @Test
    void updateDoesNotOverwriteIdentityColumns() {
        MapperSpy spy = new MapperSpy();
        SysGroup existing = new SysGroup();
        existing.setId(555L);
        spy.existing = existing;

        service(spy).upsertGroup(dto("ou_owner", "张三"));

        SysGroup update = spy.updated.get(0);
        // 租户 / 平台 / 群聊 ID 是身份，不能被同步覆盖（否则等于换了一个群）。
        assertNull(update.getTenantId(), "不得覆盖租户");
        assertNull(update.getPlatformType(), "不得覆盖平台类型");
        assertNull(update.getOpenChatId(), "不得覆盖群聊 ID");
        assertNotNull(update.getUpdatedAt(), "必须刷新更新时间");
    }

    @Test
    void ownerNameMayBeNullWithoutBreakingUpsert() {
        MapperSpy spy = new MapperSpy();
        spy.existing = null;

        // 群主名解析失败时（非群成员 / 权限不足）必须是 null，而不是空串或异常。
        service(spy).upsertGroup(dto("ou_owner", null));

        assertEquals(1, spy.inserted.size());
        assertNull(spy.inserted.get(0).getOwnerName());
        assertEquals("ou_owner", spy.inserted.get(0).getOwnerId(),
                "名字缺失不影响身份落库——权限判定只看 ownerId");
    }
}
