package com.nevermiss.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.extension.plugins.pagination.Page;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.model.mapper.SysFileMapper;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.model.vo.FileInfoVO;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.Collection;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 模板选择器的文件查询（见 docs/specs/Assistant_Document_Generation.md G5）。
 *
 * <p>重点保护的不变量：
 * 1. <b>可见范围是硬约束</b>——群组为空时返回空，绝不退化为查询全部文件；
 * 2. 只返回已同步完成的文件（未同步的没有字节，选中必然失败）；
 * 3. 分页参数被夹紧到合理区间。
 */
class GroupServiceTemplatePickerTest {

    /**
     * MyBatis-Plus 的 LambdaQueryWrapper 渲染 SQL 时需要 TableInfo 缓存，
     * 单元测试不启动 Spring 上下文，故手动初始化一次。
     */
    @org.junit.jupiter.api.BeforeAll
    static void initTableInfo() {
        com.baomidou.mybatisplus.core.metadata.TableInfoHelper.initTableInfo(
                new org.apache.ibatis.builder.MapperBuilderAssistant(
                        new org.apache.ibatis.session.Configuration(), ""),
                SysFile.class);
    }

    @Test
    void emptyScopeReturnsEmptyWithoutQuerying() {
        MapperState state = new MapperState();

        PageDTO<FileInfoVO> result = service(state).queryFilesForPicker(List.of(), null, 1, 20);

        assertTrue(result.getRows() == null || result.getRows().isEmpty());
        assertFalse(state.queried, "群组为空时不应发起查询");
    }

    @Test
    void nullScopeReturnsEmptyWithoutQuerying() {
        MapperState state = new MapperState();

        service(state).queryFilesForPicker(null, null, 1, 20);

        assertFalse(state.queried, "null 范围不应发起查询");
    }

    @Test
    void appliesGroupScopeAndSyncStatusFilters() {
        MapperState state = new MapperState();

        service(state).queryFilesForPicker(List.of(10L, 20L), null, 1, 20);

        assertTrue(state.queried);
        String sql = state.capturedSql;
        // 范围与同步状态都必须进入 SQL——前者是防越权的关键，后者保证选中的模板有字节
        assertTrue(sql.contains("groupId"), "应限定群组，实际 SQL: " + sql);
        assertTrue(sql.contains("syncStatus"), "应限定同步状态，实际 SQL: " + sql);
        assertTrue(valuesContain(state.capturedValues, 2), "sync_status 应为 2，实际: " + state.capturedValues);
    }

    @Test
    void appliesKeywordFilterWhenProvided() {
        MapperState state = new MapperState();

        service(state).queryFilesForPicker(List.of(10L), "报价", 1, 20);

        assertTrue(state.capturedSql.contains("fileName"), "关键词应作用于文件名，实际: " + state.capturedSql);
        assertTrue(state.capturedValues.stream()
                        .anyMatch(v -> String.valueOf(v).contains("报价")),
                "关键词值应进入参数，实际: " + state.capturedValues);
    }

    @Test
    void skipsKeywordFilterWhenBlank() {
        MapperState state = new MapperState();

        service(state).queryFilesForPicker(List.of(10L), "   ", 1, 20);

        assertFalse(state.capturedSql.contains("fileName"),
                "空关键词不应产生文件名条件，实际: " + state.capturedSql);
    }

    @Test
    void clampsPageSizeToMaximum() {
        MapperState state = new MapperState();

        PageDTO<FileInfoVO> result = service(state).queryFilesForPicker(List.of(10L), null, 1, 10_000);

        assertEquals(100L, result.getPageSize(), "每页条数应被夹紧到 100");
    }

    @Test
    void clampsPageNumberToAtLeastOne() {
        MapperState state = new MapperState();

        PageDTO<FileInfoVO> result = service(state).queryFilesForPicker(List.of(10L), null, -5, 20);

        assertEquals(1L, result.getPageIndex(), "页码最小为 1");
    }

    @Test
    void mapsRowsToFileInfo() {
        MapperState state = new MapperState();
        SysFile f = new SysFile();
        f.setId(7L);
        f.setFileName("报价单.docx");
        f.setGroupId(10L);
        state.pageRows = List.of(f);

        PageDTO<FileInfoVO> result = service(state).queryFilesForPicker(List.of(10L), null, 1, 20);

        assertTrue(result.getRows() != null && !result.getRows().isEmpty());
        assertEquals(Long.valueOf(7L), result.getRows().get(0).getId());
        assertEquals("报价单.docx", result.getRows().get(0).getName());
    }

    // ---------- 夹具 ----------

    private GroupServiceImpl service(MapperState state) {
        GroupServiceImpl service = new GroupServiceImpl();
        ReflectionTestUtils.setField(service, "sysFileMapper", mapper(state));
        // toFileInfoVO 会按 groupId 查群名，缺它会在映射时 NPE
        ReflectionTestUtils.setField(service, "sysGroupMapper", groupMapper());
        // 合并实现会读生成物；不注入会 NPE
        ReflectionTestUtils.setField(service, "generatedDocumentMapper", generatedMapper(state));
        return service;
    }

    /** 生成物 mapper 桩：默认返回空列表。 */
    private com.nevermiss.model.mapper.GeneratedDocumentMapper generatedMapper(MapperState state) {
        return (com.nevermiss.model.mapper.GeneratedDocumentMapper) Proxy.newProxyInstance(
                com.nevermiss.model.mapper.GeneratedDocumentMapper.class.getClassLoader(),
                new Class<?>[]{com.nevermiss.model.mapper.GeneratedDocumentMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectList" -> state.generatedRows;
                    case "toString" -> "GeneratedDocumentMapperFake";
                    default -> defaultValue(method.getReturnType());
                });
    }

    private SysGroupMapper groupMapper() {
        return (SysGroupMapper) Proxy.newProxyInstance(
                SysGroupMapper.class.getClassLoader(),
                new Class<?>[]{SysGroupMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectNameById" -> "群聊A";
                    case "toString" -> "SysGroupMapperFake";
                    default -> defaultValue(method.getReturnType());
                });
    }

    private SysFileMapper mapper(MapperState state) {
        return (SysFileMapper) Proxy.newProxyInstance(
                SysFileMapper.class.getClassLoader(),
                new Class<?>[]{SysFileMapper.class},
                (proxy, method, args) -> {
                    if ("selectList".equals(method.getName())) {
                        state.queried = true;
                        Object condition = args[0];
                        if (condition instanceof LambdaQueryWrapper<?> wrapper) {
                            // paramNameValuePairs 在 wrapper 构造后为空，
                            // 需先触发 SQL 生成才会填充
                            state.capturedSql = wrapper.getSqlSegment();
                            state.capturedValues = new ArrayList<>(
                                    wrapper.getParamNameValuePairs().values());
                        }
                        return state.pageRows;
                    }
                    if ("toString".equals(method.getName())) {
                        return "SysFileMapperFake";
                    }
                    return defaultValue(method.getReturnType());
                });
    }

    private boolean valuesContain(Collection<Object> values, Object expected) {
        if (values == null) {
            return false;
        }
        return values.stream().anyMatch(v -> {
            if (v == null) {
                return false;
            }
            if (v instanceof Collection<?> c) {
                return c.contains(expected);
            }
            if (v instanceof Object[] arr) {
                for (Object o : arr) {
                    if (expected.equals(o)) {
                        return true;
                    }
                }
                return false;
            }
            return expected.equals(v) || String.valueOf(expected).equals(String.valueOf(v));
        });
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

    private static final class MapperState {
        boolean queried;
        String capturedSql = "";
        Long capturedPageIndex;
        Long capturedPageSize;
        Collection<Object> capturedValues;
        List<SysFile> pageRows = List.of();
        List<com.nevermiss.model.entity.GeneratedDocument> generatedRows = List.of();
    }
}
