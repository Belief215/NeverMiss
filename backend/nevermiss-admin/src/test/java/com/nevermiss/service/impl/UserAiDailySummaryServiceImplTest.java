package com.nevermiss.service.impl;

import com.nevermiss.model.dto.DailySummaryGenerateRequestDTO;
import com.nevermiss.model.entity.AiBatch;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.UserAiDailySummary;
import com.nevermiss.model.mapper.AiBatchMapper;
import com.nevermiss.model.mapper.UserAiDailySummaryMapper;
import com.nevermiss.model.vo.UserAiDailySummaryVO;
import com.nevermiss.service.AiHttpClientService;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.UserAiDailySummaryService;
import org.junit.jupiter.api.Test;

import java.lang.reflect.Proxy;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class UserAiDailySummaryServiceImplTest {

    /**
     * 回归保护：摘要写入必须按 (user_id, summary_date) 定位。
     *
     * <p>历史页启用后每用户可保留多天记录（见 Summary_History_Page_Design.md 7.3）。
     * 若退回按 user_id 更新，同一用户的历史摘要会被当天内容覆盖。
     *
     * <p>断言刻意针对"旧方法未被调用"，而不是"新方法被调用"：后者会被
     * upsert 的 insert 兜底路径满足，从而变成空转断言。
     */
    @Test
    void summaryWriteNeverFallsBackToUserIdOnlyUpdate() {
        State state = new State();
        state.sourceItems.add(sourceItem(1L, "A"));
        state.calls.clear();

        UserAiDailySummaryService service = new UserAiDailySummaryServiceImpl(
                mapper(state),
                groupService(state),
                aiClient(state),
                aiBatchMapper(state)
        );

        service.generateDailySummary(900L, List.of(10L), LocalDate.of(2026, 9, 5));

        assertTrue(!state.calls.contains("updateByUserId"),
                "不得按 user_id 更新（会覆盖该用户历史摘要），实际调用: " + state.calls);
        assertTrue(!state.calls.contains("selectByUserId"),
                "读取当天摘要不得使用无语义排序的 selectByUserId，实际调用: " + state.calls);
    }

    @Test
    void generateDailySummaryReusesSameRequestFingerprintWithoutSecondAiCall() {
        State state = new State();
        state.sourceItems.add(sourceItem(1L, "A"));

        UserAiDailySummaryService service = new UserAiDailySummaryServiceImpl(
                mapper(state),
                groupService(state),
                aiClient(state),
                aiBatchMapper(state)
        );

        LocalDate date = LocalDate.of(2026, 9, 5);
        UserAiDailySummaryVO first = service.generateDailySummary(900L, List.of(10L), date);
        UserAiDailySummaryVO second = service.generateDailySummary(900L, List.of(10L), date);

        assertEquals(1, state.aiCallCount.get(), "Same request fingerprint should skip second model call");
        assertEquals(2, state.generatedCount);
        assertEquals(second.getSummaryText(), first.getSummaryText());
        assertEquals(state.dailySummary.getRequestHash(), state.dailySummary.getRequestHash());
        assertTrue(state.dailySummary.getRequestHash() != null && !state.dailySummary.getRequestHash().isBlank());
    }

    @Test
    void generateDailySummaryCreatesLedgerBatchAndPersistsBatchId() {
        State state = new State();
        state.sourceItems.add(sourceItem(1L, "A"));

        UserAiDailySummaryService service = new UserAiDailySummaryServiceImpl(
                mapper(state),
                groupService(state),
                aiClient(state),
                aiBatchMapper(state)
        );

        LocalDate date = LocalDate.of(2026, 9, 5);
        service.generateDailySummary(900L, List.of(10L), date);

        assertEquals(1, state.aiCallCount.get());
        assertTrue(state.createdBatchId != null && state.createdBatchId.startsWith("DS-"));
        assertEquals(state.dailySummary.getBatchId(), state.createdBatchId);
    }

    @Test
    void generateDailySummaryWithChangedSourceCallsAiAgain() {
        State state = new State();
        state.sourceItems.add(sourceItem(1L, "A"));

        UserAiDailySummaryService service = new UserAiDailySummaryServiceImpl(
                mapper(state),
                groupService(state),
                aiClient(state),
                aiBatchMapper(state)
        );

        LocalDate date = LocalDate.of(2026, 9, 5);
        service.generateDailySummary(900L, List.of(10L), date);

        state.sourceItems.clear();
        state.sourceItems.add(sourceItem(1L, "B"));
        state.dailySummary = null;
        service.generateDailySummary(900L, List.of(10L), date);

        assertEquals(2, state.aiCallCount.get(), "Changed source should generate a new summary");
    }

    private UserAiDailySummaryMapper mapper(State state) {
        return (UserAiDailySummaryMapper) Proxy.newProxyInstance(
                UserAiDailySummaryMapper.class.getClassLoader(),
                new Class<?>[]{UserAiDailySummaryMapper.class},
                (proxy, method, args) -> {
                    String name = method.getName();
                    state.calls.add(name);
                    // 仅保留现行方法；若代码退回旧方法（selectByUserId / updateByUserId），
                    // 这里不会匹配，调用会被记录到 state.calls 并由回归测试捕获。
                    if ("selectLatestByUserId".equals(name)) {
                        return state.dailySummary;
                    }
                    if ("selectByUserAndDate".equals(name)) {
                        return state.dailySummary;
                    }
                    if ("updateByUserAndDate".equals(name)) {
                        UserAiDailySummary updated = new UserAiDailySummary();
                        updated.setTenantId((String) args[0]);
                        updated.setUserId((Long) args[1]);
                        updated.setSummaryDate((LocalDate) args[2]);
                        updated.setBatchId((String) args[3]);
                        updated.setRequestHash((String) args[4]);
                        updated.setSummaryText((String) args[5]);
                        updated.setStatus((Integer) args[6]);
                        updated.setErrorMessage((String) args[7]);
                        updated.setGeneratedAt((LocalDateTime) args[8]);
                        state.dailySummary = updated;
                        if (updated.getStatus() != null && updated.getStatus() == UserAiDailySummaryService.STATUS_GENERATED) {
                            state.generatedCount++;
                        }
                        return 1;
                    }
                    if ("insert".equals(name)) {
                        UserAiDailySummary entity = (UserAiDailySummary) args[0];
                        state.dailySummary = entity;
                        if (entity.getStatus() != null && entity.getStatus() == UserAiDailySummaryService.STATUS_GENERATED) {
                            state.generatedCount++;
                        }
                        return 1;
                    }
                    return defaultValue(method.getReturnType());
                }
        );
    }

    private AiBatchMapper aiBatchMapper(State state) {
        return (AiBatchMapper) Proxy.newProxyInstance(
                AiBatchMapper.class.getClassLoader(),
                new Class<?>[]{AiBatchMapper.class},
                (proxy, method, args) -> {
                    String name = method.getName();
                    if ("insert".equals(name)) {
                        AiBatch batch = (AiBatch) args[0];
                        state.createdBatchId = batch.getBatchId();
                        return 1;
                    }
                    if ("selectByBatchId".equals(name)) {
                        AiBatch batch = new AiBatch();
                        batch.setBatchId((String) args[0]);
                        batch.setStatus("CLAIMED");
                        return batch;
                    }
                    if ("updateResponseHash".equals(name)) {
                        return 1;
                    }
                    if ("updateStatus".equals(name)) {
                        return 1;
                    }
                    if ("updateFailure".equals(name)) {
                        return 1;
                    }
                    return defaultValue(method.getReturnType());
                }
        );
    }

    private GroupService groupService(State state) {
        return (GroupService) Proxy.newProxyInstance(
                GroupService.class.getClassLoader(),
                new Class<?>[]{GroupService.class},
                (proxy, method, args) -> {
                    if ("queryDailySummarySourceItems".equals(method.getName())) {
                        return state.sourceItems;
                    }
                    if ("toString".equals(method.getName())) {
                        return "GroupServiceFake";
                    }
                    return defaultValue(method.getReturnType());
                }
        );
    }

    private AiHttpClientService aiClient(State state) {
        return (AiHttpClientService) Proxy.newProxyInstance(
                AiHttpClientService.class.getClassLoader(),
                new Class<?>[]{AiHttpClientService.class},
                (proxy, method, args) -> {
                    if ("generateDailySummary".equals(method.getName()) && args.length == 1 && args[0] instanceof DailySummaryGenerateRequestDTO) {
                        state.aiCallCount.incrementAndGet();
                        return "summary-" + state.aiCallCount.get();
                    }
                    if ("toString".equals(method.getName())) {
                        return "AiHttpClientServiceFake";
                    }
                    return defaultValue(method.getReturnType());
                }
        );
    }

    private ExtractedItem sourceItem(Long id, String title) {
        ExtractedItem item = new ExtractedItem();
        item.setId(id);
        item.setGroupId(null);
        item.setTenantId("tenant-a");
        item.setItemType("TASK");
        item.setTitle(title);
        item.setContent(title + "-content");
        item.setPriority("P1");
        item.setStatus(0);
        item.setFileCount(0);
        item.setImportancePercentage(80);
        return item;
    }

    private Object defaultValue(Class<?> type) {
        if (!type.isPrimitive()) return null;
        if (type == boolean.class) return false;
        if (type == int.class) return 0;
        if (type == long.class) return 0L;
        return null;
    }

    private static class State {
        private UserAiDailySummary dailySummary;
        private String createdBatchId;
        private final AtomicInteger aiCallCount = new AtomicInteger();
        private int generatedCount;
        private final List<ExtractedItem> sourceItems = new java.util.ArrayList<>();
        /** 记录 Mapper 实际被调用的方法名，用于回归断言。 */
        private final List<String> calls = new java.util.ArrayList<>();
    }
}
