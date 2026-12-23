package com.nevermiss.model;

import com.baomidou.mybatisplus.annotation.TableName;
import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.mapper.SysAccountMapper;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class MultiPlatformIdentitySchemaTest {

    @Test
    void mapsAccountAndPlatformIdentityModels() throws NoSuchFieldException {
        assertEquals("sys_account", SysAccount.class.getAnnotation(TableName.class).value());
        assertEquals(Long.class, SysUser.class.getDeclaredField("accountId").getType());
        assertTrue(BaseMapper.class.isAssignableFrom(SysAccountMapper.class));
    }

    @Test
    void baselineSchemaContainsPhaseOneSchema() throws IOException {
        String schemaSql = Files.readString(
                Path.of("src/main/resources/db/migration/V1__baseline_schema.sql"));

        assertTrue(schemaSql.contains("CREATE TABLE `sys_account`"));
        assertTrue(schemaSql.contains("UNIQUE KEY `uk_mobile` (`mobile`)"));
        assertTrue(schemaSql.contains("`account_id` bigint(20) DEFAULT NULL"));
        assertTrue(schemaSql.contains("KEY `idx_account_id` (`account_id`)"));
    }
}
