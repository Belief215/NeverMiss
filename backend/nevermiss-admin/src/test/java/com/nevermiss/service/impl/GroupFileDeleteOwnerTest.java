package com.nevermiss.service.impl;

import com.nevermiss.common.BusinessException;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.mapper.ExtractedItemMapper;
import com.nevermiss.model.mapper.SysFileMapper;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import com.nevermiss.service.MinioStorageService;
import com.nevermiss.service.model.ObjectStorageResult;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.io.InputStream;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 群文件删除权限：**仅群聊所有者**。
 *
 * <p>规则见 `docs/specs/Assistant_Document_Generation_v2.md` §6.2。与生成物
 * （按 account_id 隔离、创建者可删）不同，群文件在群内共享，但删除权只归群主。
 *
 * <p>本组用例保护的是一条**最容易被写错的越权路径**：只校验"是不是群主"
 * 而忘了先校验"文件在不在自己可见范围内"——那会让任何群主删掉别人群里的文件。
 * 因此每个"非群主被拒"的用例都同时确认**没有发生删除**。
 */
class GroupFileDeleteOwnerTest {

    private static final long ACCOUNT = 900L;
    private static final long GROUP_ID = 10L;
    private static final long FILE_ID = 55L;
    private static final String OWNER_OPEN_ID = "ou_owner";

    private GroupServiceImpl service;
    private final List<Long> deletedFileIds = new ArrayList<>();
    private final List<String> removedPaths = new ArrayList<>();
    private SysFile file;
    private SysGroup group;
    private List<SysUser> identities;

    @BeforeEach
    void setUp() {
        service = new GroupServiceImpl();

        file = new SysFile();
        file.setId(FILE_ID);
        file.setGroupId(GROUP_ID);
        file.setFileName("周报.docx");
        file.setStoragePath("group/10/report.docx");

        group = new SysGroup();
        group.setId(GROUP_ID);
        group.setOwnerId(OWNER_OPEN_ID);

        identities = new ArrayList<>();
        deletedFileIds.clear();
        removedPaths.clear();

        ReflectionTestUtils.setField(service, "sysFileMapper",
                proxy(SysFileMapper.class, (m, a) -> {
                    if ("selectById".equals(m)) return file;
                    if ("deleteById".equals(m)) {
                        deletedFileIds.add((Long) a[0]);
                        return 1;
                    }
                    return null;
                }));
        ReflectionTestUtils.setField(service, "sysGroupMapper",
                proxy(SysGroupMapper.class, (m, a) ->
                        "selectById".equals(m) ? group : null));
        ReflectionTestUtils.setField(service, "sysUserMapper",
                proxy(SysUserMapper.class, (m, a) ->
                        "selectActiveByAccountId".equals(m) ? identities : null));
        ReflectionTestUtils.setField(service, "minioStorageService", storageStub());
    }

    private SysUser identity(String openId) {
        SysUser u = new SysUser();
        u.setOpenId(openId);
        u.setAccountId(ACCOUNT);
        return u;
    }

    // ---------- 群主可以删 ----------

    @Test
    void ownerCanDeleteGroupFile() {
        identities.add(identity(OWNER_OPEN_ID));

        service.deleteGroupFile(ACCOUNT, FILE_ID, List.of(GROUP_ID));

        assertEquals(List.of(FILE_ID), deletedFileIds, "群主应能删除记录");
        assertEquals(List.of("group/10/report.docx"), removedPaths,
                "必须同时删除存储对象，否则留下孤儿文件");
    }

    /** 一个主账号可绑定多个平台身份，其中任意一个是群主即可。 */
    @Test
    void ownerCheckConsidersAllBoundPlatformIdentities() {
        identities.add(identity("ou_other"));
        identities.add(identity(OWNER_OPEN_ID));

        service.deleteGroupFile(ACCOUNT, FILE_ID, List.of(GROUP_ID));

        assertEquals(List.of(FILE_ID), deletedFileIds);
    }

    // ---------- 非群主不能删 ----------

    @Test
    void nonOwnerIsRejectedAndNothingIsDeleted() {
        identities.add(identity("ou_someone_else"));

        BusinessException e = assertThrows(BusinessException.class,
                () -> service.deleteGroupFile(ACCOUNT, FILE_ID, List.of(GROUP_ID)));

        assertEquals(401, e.getCode());
        assertTrue(e.getMessage().contains("群聊所有者"), "提示应说明只有群主可删");
        assertTrue(deletedFileIds.isEmpty(), "非群主不得删除记录");
        assertTrue(removedPaths.isEmpty(), "非群主不得删除存储对象");
    }

    @Test
    void accountWithNoBoundIdentityIsRejected() {
        // identities 为空：账号没有任何平台身份
        assertThrows(BusinessException.class,
                () -> service.deleteGroupFile(ACCOUNT, FILE_ID, List.of(GROUP_ID)));
        assertTrue(deletedFileIds.isEmpty());
    }

    /**
     * **最容易写错的越权路径**：文件不在自己可见范围内时，即便本人是某个群的群主，
     * 也不能删这个文件。若实现只查"是不是群主"而漏掉范围校验，本用例会失败。
     */
    @Test
    void fileOutsideVisibleScopeIsRejectedEvenForAnOwner() {
        identities.add(identity(OWNER_OPEN_ID));

        // 可见范围里没有该文件所属的群
        BusinessException e = assertThrows(BusinessException.class,
                () -> service.deleteGroupFile(ACCOUNT, FILE_ID, List.of(999L)));

        assertEquals(401, e.getCode());
        assertTrue(deletedFileIds.isEmpty(), "越权文件绝不能被删除");
        assertTrue(removedPaths.isEmpty());
    }

    @Test
    void emptyVisibleScopeIsRejected() {
        identities.add(identity(OWNER_OPEN_ID));

        assertThrows(BusinessException.class,
                () -> service.deleteGroupFile(ACCOUNT, FILE_ID, List.of()));
        assertTrue(deletedFileIds.isEmpty());
    }

    // ---------- 群主未知 ----------

    /**
     * 群主字段为空时**拒绝**而不是放行：否则"不知道谁是群主"就等于
     * "所有人都能删"，这比暂时不能删危险得多。
     */
    @Test
    void missingOwnerInfoFailsClosed() {
        group.setOwnerId(null);
        identities.add(identity(OWNER_OPEN_ID));

        BusinessException e = assertThrows(BusinessException.class,
                () -> service.deleteGroupFile(ACCOUNT, FILE_ID, List.of(GROUP_ID)));

        assertEquals(401, e.getCode());
        assertTrue(e.getMessage().contains("尚未同步群主"), "应说明原因，便于运维定位");
        assertTrue(deletedFileIds.isEmpty(), "群主未知时不得删除");
    }

    @Test
    void blankOwnerInfoFailsClosed() {
        group.setOwnerId("   ");
        identities.add(identity(OWNER_OPEN_ID));

        assertThrows(BusinessException.class,
                () -> service.deleteGroupFile(ACCOUNT, FILE_ID, List.of(GROUP_ID)));
        assertTrue(deletedFileIds.isEmpty());
    }

    // ---------- 不存在的资源 ----------

    @Test
    void missingFileIsRejected() {
        identities.add(identity(OWNER_OPEN_ID));
        file = null;

        assertThrows(BusinessException.class,
                () -> service.deleteGroupFile(ACCOUNT, FILE_ID, List.of(GROUP_ID)));
        assertTrue(deletedFileIds.isEmpty());
    }

    // ---------- helpers ----------

    private MinioStorageService storageStub() {
        return new MinioStorageService() {
            @Override
            public ObjectStorageResult upload(String objectName, InputStream in,
                                              long size, String contentType) {
                throw new UnsupportedOperationException();
            }

            @Override
            public boolean objectExists(String storagePath) {
                return true;
            }

            @Override
            public String generatePresignedGetUrl(String storagePath) {
                return "https://minio.test/" + storagePath;
            }

            @Override
            public InputStream download(String storagePath) {
                throw new UnsupportedOperationException();
            }

            @Override
            public void remove(String storagePath) {
                removedPaths.add(storagePath);
            }
        };
    }

    @SuppressWarnings("unchecked")
    private static <T> T proxy(Class<T> type, java.util.function.BiFunction<String, Object[], Object> handler) {
        return (T) Proxy.newProxyInstance(type.getClassLoader(), new Class<?>[]{type},
                (p, method, args) -> handler.apply(method.getName(), args));
    }
}
