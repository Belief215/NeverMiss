package com.nevermiss.service.impl;

import com.nevermiss.common.BusinessException;
import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.mapper.ExtractedItemMapper;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class GroupServiceAiLifecycleApplyTest {

    @Test
    void actionZeroInsertsNewItemWithGroupAndTenant() {
        State state = new State();

        List<ExtractedItem> inserted = service(state).applyAiExtractionResults(
                List.of(result(0, null, "新任务", "新任务内容", List.of("msg-new"))),
                10L,
                "tenant-a"
        );

        assertEquals(1, inserted.size());
        ExtractedItem item = state.insertedItems.getFirst();
        assertEquals(10L, item.getGroupId());
        assertEquals("tenant-a", item.getTenantId());
        assertEquals("新任务", item.getTitle());
        assertEquals(List.of("msg-new"), item.getSourceMsgIds());
        assertEquals(0, item.getStatus());
    }

    @Test
    void actionOneUpdatesExistingItemAndMergesSourceIds() {
        State state = new State();
        state.items.put(101L, existingItem(101L, 10L, "旧任务", List.of("msg-old"), 0));

        List<ExtractedItem> affectedItems = service(state).applyAiExtractionResults(
                List.of(result(1, 101L, "旧任务更新", "补充了最新进展", List.of("msg-new", "msg-old"))),
                10L,
                "tenant-a"
        );

        assertEquals(1, affectedItems.size());
        assertEquals(101L, affectedItems.getFirst().getId());
        ExtractedItem updated = state.updatedItems.getFirst();
        assertEquals(101L, updated.getId());
        assertEquals("旧任务更新", updated.getTitle());
        assertEquals("补充了最新进展", updated.getContent());
        assertEquals(List.of("msg-old", "msg-new"), updated.getSourceMsgIds());
        assertEquals(0, updated.getStatus());
    }

    @Test
    void actionTwoMarksExistingItemDone() {
        State state = new State();
        state.items.put(101L, existingItem(101L, 10L, "旧任务", List.of("msg-old"), 0));

        List<ExtractedItem> affectedItems = service(state).applyAiExtractionResults(
                List.of(result(2, 101L, "旧任务完成", "根据最新消息已完成", List.of("msg-done"))),
                10L,
                "tenant-a"
        );

        assertEquals(1, affectedItems.size());
        assertEquals(101L, affectedItems.getFirst().getId());
        ExtractedItem updated = state.updatedItems.getFirst();
        assertEquals(1, updated.getStatus());
        assertEquals(List.of("msg-old", "msg-done"), updated.getSourceMsgIds());
    }

    @Test
    void invalidTargetIsRejectedInsteadOfInserted() {
        State state = new State();
        state.items.put(101L, existingItem(101L, 20L, "其他群任务", List.of("msg-old"), 0));

        assertThrows(IllegalStateException.class, () -> service(state).applyAiExtractionResults(
                List.of(result(1, 101L, "不应更新", "跨群 target", List.of("msg-new"))),
                10L,
                "tenant-a"
        ));

        assertTrue(state.insertedItems.isEmpty());
        assertTrue(state.updatedItems.isEmpty());
    }

    @Test
    void crossTenantTargetIsRejectedInsteadOfUpdated() {
        State state = new State();
        ExtractedItem item = existingItem(101L, 10L, "其他租户任务", List.of("msg-old"), 0);
        item.setTenantId("tenant-b");
        state.items.put(101L, item);

        assertThrows(IllegalStateException.class, () -> service(state).applyAiExtractionResults(
                List.of(result(1, 101L, "不应更新", "跨租户 target", List.of("msg-new"))),
                10L,
                "tenant-a"
        ));

        assertTrue(state.updatedItems.isEmpty());
    }

    @Test
    void archiveInsightTaskMarksVisiblePendingItemDone() {
        State state = new State();
        state.items.put(101L, existingItem(101L, 10L, "待归档任务", List.of("msg-old"), 0));

        service(state).archiveInsightTask(101L, List.of(10L, 20L));

        assertEquals(101L, state.lastStatusItemId);
        assertEquals(1, state.lastStatus);
    }

    @Test
    void archiveInsightTaskRejectsGroupOutsideScope() {
        State state = new State();
        state.items.put(101L, existingItem(101L, 30L, "不可见任务", List.of("msg-old"), 0));

        assertThrows(BusinessException.class, () -> service(state).archiveInsightTask(101L, List.of(10L, 20L)));

        assertNull(state.lastStatusItemId);
    }

    private GroupServiceImpl service(State state) {
        GroupServiceImpl service = new GroupServiceImpl();
        ReflectionTestUtils.setField(service, "extractedItemMapper", extractedItemMapper(state));
        return service;
    }

    private ExtractedItemMapper extractedItemMapper(State state) {
        return (ExtractedItemMapper) Proxy.newProxyInstance(
                ExtractedItemMapper.class.getClassLoader(),
                new Class<?>[]{ExtractedItemMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectById" -> state.items.get((Long) args[0]);
                    case "insert" -> {
                        state.insertedItems.add((ExtractedItem) args[0]);
                        yield 1;
                    }
                    case "updateById" -> {
                        state.updatedItems.add((ExtractedItem) args[0]);
                        yield 1;
                    }
                    case "updateStatus" -> {
                        state.lastStatusItemId = (Long) args[0];
                        state.lastStatus = (Integer) args[1];
                        yield 1;
                    }
                    case "toString" -> "ExtractedItemMapperFake";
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

    private ExtractedItem existingItem(Long id, Long groupId, String title, List<String> sourceMsgIds, int status) {
        ExtractedItem item = new ExtractedItem();
        item.setId(id);
        item.setGroupId(groupId);
        item.setTenantId("tenant-a");
        item.setItemType("TASK");
        item.setTitle(title);
        item.setContent(title);
        item.setPriority("P1");
        item.setOwners(List.of("张三"));
        item.setSourceMsgIds(sourceMsgIds);
        item.setFileCount(0);
        item.setStatus(status);
        return item;
    }

    private AiExtractedItemResultDTO result(Integer action, Long targetId, String title, String content, List<String> sourceMsgIds) {
        AiExtractedItemResultDTO result = new AiExtractedItemResultDTO();
        result.setAction(action);
        result.setTargetId(targetId);
        result.setItemType("TASK");
        result.setTitle(title);
        result.setContent(content);
        result.setPriority("P1");
        result.setDueTime(LocalDateTime.parse("2026-07-12T18:00:00"));
        result.setAiReasoning("测试推理");
        result.setSourceMsgIds(sourceMsgIds);
        result.setImportancePercentage(80);
        result.setTag("测试");
        result.setFileCount(0);
        result.setOwners(List.of("张三"));
        return result;
    }

    private static class State {
        private final Map<Long, ExtractedItem> items = new HashMap<>();
        private final List<ExtractedItem> insertedItems = new ArrayList<>();
        private final List<ExtractedItem> updatedItems = new ArrayList<>();
        private Long lastStatusItemId;
        private Integer lastStatus;
    }
}
