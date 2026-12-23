package com.nevermiss.service.impl;

import com.nevermiss.common.BusinessException;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.mapper.SysFileMapper;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.service.MinioStorageService;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class GroupServiceFileAccountScopeTest {

    @Test
    void accountScopedDownloadRequiresMonitoredGroupAndMatchingSource() {
        MapperState state = new MapperState();
        state.file = file(1L, 10L, "tenant-a", 1);
        state.group = group(10L, "tenant-a", 1);

        String url = service(state).downloadFile(1L, List.of(10L, 20L));

        assertEquals("presigned-url", url);
        assertEquals("object/path", state.objectExistsPath);
        assertEquals("object/path", state.presignedPath);
    }

    @Test
    void accountScopedDownloadRejectsUnmonitoredGroup() {
        MapperState state = new MapperState();
        state.file = file(1L, 10L, "tenant-a", 1);
        state.group = group(10L, "tenant-a", 1);

        assertThrows(BusinessException.class, () -> service(state).downloadFile(1L, List.of(20L)));
    }

    @Test
    void accountScopedDownloadRejectsMismatchedGroupSource() {
        MapperState state = new MapperState();
        state.file = file(1L, 10L, "tenant-a", 1);
        state.group = group(10L, "tenant-b", 1);

        assertThrows(BusinessException.class, () -> service(state).downloadFile(1L, List.of(10L)));
    }

    private GroupServiceImpl service(MapperState state) {
        GroupServiceImpl service = new GroupServiceImpl();
        ReflectionTestUtils.setField(service, "sysFileMapper", sysFileMapper(state));
        ReflectionTestUtils.setField(service, "sysGroupMapper", sysGroupMapper(state));
        ReflectionTestUtils.setField(service, "minioStorageService", minioStorageService(state));
        return service;
    }

    private SysFileMapper sysFileMapper(MapperState state) {
        return (SysFileMapper) Proxy.newProxyInstance(
                SysFileMapper.class.getClassLoader(),
                new Class<?>[]{SysFileMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectById" -> state.file;
                    case "toString" -> "SysFileMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private SysGroupMapper sysGroupMapper(MapperState state) {
        return (SysGroupMapper) Proxy.newProxyInstance(
                SysGroupMapper.class.getClassLoader(),
                new Class<?>[]{SysGroupMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectById" -> state.group;
                    case "toString" -> "SysGroupMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private MinioStorageService minioStorageService(MapperState state) {
        return (MinioStorageService) Proxy.newProxyInstance(
                MinioStorageService.class.getClassLoader(),
                new Class<?>[]{MinioStorageService.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "objectExists" -> {
                        state.objectExistsPath = (String) args[0];
                        yield true;
                    }
                    case "generatePresignedGetUrl" -> {
                        state.presignedPath = (String) args[0];
                        yield "presigned-url";
                    }
                    case "toString" -> "MinioStorageServiceFake";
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

    private SysFile file(Long id, Long groupId, String tenantId, Integer platformType) {
        SysFile file = new SysFile();
        file.setId(id);
        file.setGroupId(groupId);
        file.setTenantId(tenantId);
        file.setPlatformType(platformType);
        file.setSyncStatus(2);
        file.setStoragePath("object/path");
        return file;
    }

    private SysGroup group(Long id, String tenantId, Integer platformType) {
        SysGroup group = new SysGroup();
        group.setId(id);
        group.setTenantId(tenantId);
        group.setPlatformType(platformType);
        return group;
    }

    private static class MapperState {
        private SysFile file;
        private SysGroup group;
        private String objectExistsPath;
        private String presignedPath;
    }
}
