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
    void initSqlContainsPhaseOneSchema() throws IOException {
        String initSql = Files.readString(Path.of("init.sql"));

        assertTrue(initSql.contains("CREATE TABLE `sys_account`"));
        assertTrue(initSql.contains("UNIQUE KEY `uk_mobile` (`mobile`)"));
        assertTrue(initSql.contains("`account_id` bigint(20) DEFAULT NULL"));
        assertTrue(initSql.contains("KEY `idx_account_id` (`account_id`)"));
    }
}
