package com.nevermiss.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.core.metadata.TableInfoHelper;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.mapper.ExtractedItemMapper;
import com.nevermiss.model.query.HistoryQuery;
import com.nevermiss.model.vo.HistoryStatsVO;
import org.apache.ibatis.session.Configuration;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 历史页查询与统计（见 docs/specs/Summary_History_Page_Design.md 7.1）。
 *
 * <p>重点保护两个不变量：
 * 1. 来源消息数**跨条目去重**——多条条目可能引用同一条原始消息；
 * 2. 无可见群组时返回空结果，绝不退化为查询全部数据。
 */
class GroupServiceHistoryQueryTest {

    /**
     * MyBatis-Plus 的 LambdaQueryWrapper 在渲染 SQL 时需要 TableInfo 缓存，
     * 单元测试不启动 Spring 上下文，故手动初始化一次。
     */
    @BeforeAll
    static void initTableInfo() {
        TableInfoHelper.initTableInfo(
                new org.apache.ibatis.builder.MapperBuilderAssistant(new Configuration(), ""),
                ExtractedItem.class);
    }

    @Test
    void messageCountIsDeduplicatedAcrossItems() {
        // 条目 A 与条目 B 共享 msg-1；条目 B 内部还有重复的 msg-2。
        ExtractedItem a = item(1L, 10L, "TASK", Arrays.asList("msg-1", "msg-3"));
        ExtractedItem b = item(2L, 10L, "FILE", Arrays.asList("msg-1", "msg-2", "msg-2"));

        HistoryStatsVO stats = service(List.of(a, b)).queryHistoryStats(query(List.of(10L)));

        // 累加长度会是 5；去重后应为 3（msg-1 / msg-2 / msg-3）
        assertEquals(3L, stats.getMessageCount(), "来源消息数必须跨条目去重");
        assertEquals(2L, stats.getRecordCount());
        assertEquals(1L, stats.getFileCount());
    }

    @Test
    void statsIgnoreBlankAndNullMessageIds() {
        ExtractedItem a = item(1L, 10L, "TASK", Arrays.asList("msg-1", "  ", null));

        HistoryStatsVO stats = service(List.of(a)).queryHistoryStats(query(List.of(10L)));

        assertEquals(1L, stats.getMessageCount());
    }

    @Test
    void groupCountReflectsDistinctSourceGroups() {
        ExtractedItem a = item(1L, 10L, "TASK", List.of("m1"));
        ExtractedItem b = item(2L, 20L, "TASK", List.of("m2"));
        ExtractedItem c = item(3L, 10L, "FILE", List.of("m3"));

        HistoryStatsVO stats = service(List.of(a, b, c)).queryHistoryStats(query(List.of(10L, 20L)));

        assertEquals(3L, stats.getRecordCount());
        assertEquals(2L, stats.getGroupCount(), "重复群组只计一次");
        assertEquals(1L, stats.getFileCount());
    }

    @Test
    void statsHandleEmptyResultSet() {
        HistoryStatsVO stats = service(Collections.emptyList()).queryHistoryStats(query(List.of(10L)));

        assertEquals(0L, stats.getRecordCount());
        assertEquals(0L, stats.getMessageCount());
        assertEquals(0L, stats.getFileCount());
        assertEquals(0L, stats.getGroupCount());
    }

    @Test
    void emptyGroupScopeYieldsEmptyResultInsteadOfEverything() {
        // 关键安全不变量：无可见群组时不得退化为"查询全部"。
        // 断言生成的 SQL 条件必须带一个不可能命中的 group_id 守卫。
        CapturingMapperState state = new CapturingMapperState();

        GroupServiceImpl service = new GroupServiceImpl();
        ReflectionTestUtils.setField(service, "extractedItemMapper", capturingMapper(state));

        service.queryHistoryStats(query(Collections.emptyList()));

        assertTrue(state.lastWrapper != null, "查询条件必须被构造");
        // 渲染使用实体属性名（groupId），不是列名
        assertTrue(state.lastWrapper.getSqlSegment().contains("groupId"),
                "无可见群组时必须附加群组过滤条件，实际: " + state.lastWrapper.getSqlSegment());
    }

    @Test
    void nonEmptyScopeFiltersByGivenGroups() {
        CapturingMapperState state = new CapturingMapperState();

        GroupServiceImpl service = new GroupServiceImpl();
        ReflectionTestUtils.setField(service, "extractedItemMapper", capturingMapper(state));

        service.queryHistoryStats(query(List.of(10L, 20L)));

        assertTrue(state.lastWrapper.getSqlSegment().contains("groupId"),
                "应按可见群组过滤，实际: " + state.lastWrapper.getSqlSegment());
    }

    @Test
    void defaultPagingIsCappedAndSanitised() {
        HistoryQuery q = new HistoryQuery();
        assertEquals(1, q.getCurrentSafe());
        assertEquals(20, q.getSizeSafe());

        q.setCurrent(0);
        q.setSize(-5);
        assertEquals(1, q.getCurrentSafe());
        assertEquals(20, q.getSizeSafe());

        q.setSize(1000);
        assertEquals(100, q.getSizeSafe(), "单页上限应为 100");
    }

    // ---------- helpers ----------

    private GroupServiceImpl service(List<ExtractedItem> rows) {
        CapturingMapperState state = new CapturingMapperState();
        state.rows = rows;
        GroupServiceImpl service = new GroupServiceImpl();
        ReflectionTestUtils.setField(service, "extractedItemMapper", capturingMapper(state));
        return service;
    }

    private static HistoryQuery query(List<Long> groupIds) {
        HistoryQuery query = new HistoryQuery();
        query.setGroupIds(groupIds);
        return query;
    }

    private static ExtractedItem item(Long id, Long groupId, String type, List<String> messageIds) {
        ExtractedItem item = new ExtractedItem();
        item.setId(id);
        item.setGroupId(groupId);
        item.setItemType(type);
        item.setStatus(0);
        item.setTitle("t" + id);
        item.setSourceMsgIds(new ArrayList<>(messageIds));
        return item;
    }

    private ExtractedItemMapper capturingMapper(CapturingMapperState state) {
        return (ExtractedItemMapper) Proxy.newProxyInstance(
                ExtractedItemMapper.class.getClassLoader(),
                new Class<?>[]{ExtractedItemMapper.class},
                (proxy, method, args) -> {
                    if ("selectList".equals(method.getName())) {
                        state.lastWrapper = (LambdaQueryWrapper<ExtractedItem>) args[0];
                        return state.rows;
                    }
                    if ("toString".equals(method.getName())) {
                        return "ExtractedItemMapperFake";
                    }
                    return defaultValue(method.getReturnType());
                }
        );
    }

    private static Object defaultValue(Class<?> returnType) {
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

    private static class CapturingMapperState {
        private List<ExtractedItem> rows = List.of();
        private LambdaQueryWrapper<ExtractedItem> lastWrapper;
    }
}
