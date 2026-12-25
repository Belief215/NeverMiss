package com.nevermiss.service.impl;

import com.nevermiss.model.mapper.ExtractedItemMapper;
import com.nevermiss.model.mapper.RawMessageMapper;
import com.nevermiss.model.vo.InsightStatsVO;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.assertEquals;

/**
 * T4 洞察统计口径守门测试：
 * 验证 {@code processedMessageCount} 统计的是已分析的原始消息数（{@code raw_message.processed = 2}），
 * 而不是人工已归档的 {@code extracted_item.status = 1}。
 */
class GroupServiceInsightStatsTest {

    @Test
    void getStatsCountsAnalyzedRawMessagesInsteadOfArchivedExtractedItems() {
        AtomicInteger extractedItemSelectCountCalls = new AtomicInteger(0);
        AtomicInteger rawMessageSelectCountCalls = new AtomicInteger(0);
        List<Long> extractedResponses = new ArrayList<>(List.of(4L, 2L));

        ExtractedItemMapper extractedItemMapper = (ExtractedItemMapper) Proxy.newProxyInstance(
                ExtractedItemMapper.class.getClassLoader(),
                new Class<?>[]{ExtractedItemMapper.class},
                (proxy, method, args) -> {
                    if ("selectCount".equals(method.getName())) {
                        int idx = extractedItemSelectCountCalls.getAndIncrement();
                        return idx < extractedResponses.size() ? extractedResponses.get(idx) : 999L;
                    }
                    return method.getReturnType().isPrimitive() ? 0 : null;
                }
        );

        RawMessageMapper rawMessageMapper = (RawMessageMapper) Proxy.newProxyInstance(
                RawMessageMapper.class.getClassLoader(),
                new Class<?>[]{RawMessageMapper.class},
                (proxy, method, args) -> {
                    if ("selectCount".equals(method.getName())) {
                        rawMessageSelectCountCalls.incrementAndGet();
                        return 27L;
                    }
                    return method.getReturnType().isPrimitive() ? 0 : null;
                }
        );

        GroupServiceImpl service = new GroupServiceImpl();
        ReflectionTestUtils.setField(service, "extractedItemMapper", extractedItemMapper);
        ReflectionTestUtils.setField(service, "rawMessageMapper", rawMessageMapper);

        InsightStatsVO stats = service.getStats(List.of(10L, 20L));

        assertEquals(4L, stats.getTodayInsightCount());
        assertEquals(2L, stats.getHighPriorityCount());
        assertEquals(27L, stats.getProcessedMessageCount(), "processedMessageCount 必须来自 raw_message 已分析消息数");
        assertEquals(2, extractedItemSelectCountCalls.get(), "extracted_item 仅用于今日洞察与高优先级统计（2 次）");
        assertEquals(1, rawMessageSelectCountCalls.get(), "raw_message 必须查询 1 次统计 processed=2");
    }

    @Test
    void getStatsReturnsZerosWhenGroupIdsEmpty() {
        GroupServiceImpl service = new GroupServiceImpl();
        InsightStatsVO stats = service.getStats(List.of());
        assertEquals(0L, stats.getTodayInsightCount());
        assertEquals(0L, stats.getHighPriorityCount());
        assertEquals(0L, stats.getProcessedMessageCount());
    }
}
