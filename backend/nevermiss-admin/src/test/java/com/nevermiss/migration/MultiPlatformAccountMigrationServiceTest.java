package com.nevermiss.migration;

import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.mapper.SysAccountMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import org.junit.jupiter.api.Test;

import java.lang.reflect.Proxy;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;

class MultiPlatformAccountMigrationServiceTest {

    @Test
    void previewNeverWrites() {
        MapperState state = new MapperState();
        state.users.add(user(1L, "13800138000"));
        MultiPlatformAccountMigrationService service = service(state);

        MultiPlatformAccountMigrationPlan plan = service.preview();

        assertEquals(1, plan.accountCreateCount());
        assertEquals(1, plan.identityBindCount());
        assertEquals(0, state.insertCount);
        assertEquals(0, state.bindCount);
    }

    @Test
    void migrateRequiresBackupConfirmationBeforeReadingOrWriting() {
        MapperState state = new MapperState();
        MultiPlatformAccountMigrationService service = service(state);

        assertThrows(IllegalStateException.class, () -> service.migrate(false, Path.of("unused.csv")));

        assertEquals(0, state.lockedUserReadCount);
        assertEquals(0, state.lockedAccountReadCount);
        assertEquals(0, state.insertCount);
        assertEquals(0, state.bindCount);
    }

    @Test
    void migrateIsIdempotentForExistingAccountAndBinding() throws Exception {
        MapperState state = new MapperState();
        state.accounts.add(account(10L, "13800138000"));
        SysUser user = user(1L, "13800138000");
        user.setAccountId(10L);
        state.users.add(user);
        MultiPlatformAccountMigrationService service = service(state);

        Path auditFile = Files.createTempFile("account-migration-idempotent", ".csv");
        MultiPlatformAccountMigrationPlan plan = service.migrate(true, auditFile);

        assertEquals(0, plan.accountCreateCount());
        assertEquals(0, plan.identityBindCount());
        assertEquals(0, state.insertCount);
        assertEquals(0, state.bindCount);
    }

    @Test
    void migrateCreatesAccountAndBindsIdentity() throws Exception {
        MapperState state = new MapperState();
        SysUser user = user(1L, " 13800138000 ");
        user.setNickname("测试用户");
        user.setAvatarUrl("avatar");
        user.setCreatedAt(LocalDateTime.of(2025, 1, 1, 0, 0));
        state.users.add(user);
        MultiPlatformAccountMigrationService service = service(state);

        Path auditFile = Files.createTempFile("account-migration", ".csv");
        service.migrate(true, auditFile);

        assertEquals(1, state.insertCount);
        assertEquals(1, state.bindCount);
        assertNotNull(state.insertedAccount);
        assertEquals("13800138000", state.insertedAccount.getMobile());
        assertEquals("测试用户", state.insertedAccount.getNickname());
        assertEquals(1, state.insertedAccount.getStatus());
        assertEquals(LocalDateTime.of(2025, 1, 1, 0, 0), state.insertedAccount.getCreatedAt());
        assertEquals(state.insertedAccount.getId(), user.getAccountId());
        assertEquals(
                "user_id,previous_account_id,target_account_id,mobile\n"
                        + "1,," + state.insertedAccount.getId() + ",13800138000\n",
                Files.readString(auditFile)
        );
    }

    private MultiPlatformAccountMigrationService service(MapperState state) {
        return new MultiPlatformAccountMigrationService(
                userMapper(state),
                accountMapper(state),
                new MultiPlatformAccountMigrationPlanner(),
                new MultiPlatformAccountMigrationAuditExporter()
        );
    }

    private SysUserMapper userMapper(MapperState state) {
        return (SysUserMapper) Proxy.newProxyInstance(
                SysUserMapper.class.getClassLoader(),
                new Class<?>[]{SysUserMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectList" -> List.copyOf(state.users);
                    case "selectAllForAccountMigration" -> {
                        state.lockedUserReadCount++;
                        yield List.copyOf(state.users);
                    }
                    case "bindAccountIfAbsent" -> {
                        Long userId = (Long) args[0];
                        Long accountId = (Long) args[1];
                        SysUser user = state.users.stream()
                                .filter(candidate -> candidate.getId().equals(userId))
                                .findFirst()
                                .orElse(null);
                        if (user == null || user.getAccountId() != null) {
                            yield 0;
                        }
                        user.setAccountId(accountId);
                        state.bindCount++;
                        yield 1;
                    }
                    case "toString" -> "SysUserMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private SysAccountMapper accountMapper(MapperState state) {
        return (SysAccountMapper) Proxy.newProxyInstance(
                SysAccountMapper.class.getClassLoader(),
                new Class<?>[]{SysAccountMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectList" -> List.copyOf(state.accounts);
                    case "selectAllForUpdate" -> {
                        state.lockedAccountReadCount++;
                        yield List.copyOf(state.accounts);
                    }
                    case "insert" -> {
                        if (!(args[0] instanceof SysAccount account)) {
                            yield 0;
                        }
                        state.accounts.add(account);
                        state.insertedAccount = account;
                        state.insertCount++;
                        yield 1;
                    }
                    case "toString" -> "SysAccountMapperFake";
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

    private SysUser user(Long id, String mobile) {
        SysUser user = new SysUser();
        user.setId(id);
        user.setMobile(mobile);
        user.setStatus(1);
        user.setUpdatedAt(LocalDateTime.of(2025, 1, 1, 0, 0));
        return user;
    }

    private SysAccount account(Long id, String mobile) {
        SysAccount account = new SysAccount();
        account.setId(id);
        account.setMobile(mobile);
        return account;
    }

    private static class MapperState {
        private final List<SysUser> users = new ArrayList<>();
        private final List<SysAccount> accounts = new ArrayList<>();
        private int lockedUserReadCount;
        private int lockedAccountReadCount;
        private int insertCount;
        private int bindCount;
        private SysAccount insertedAccount;
    }
}
