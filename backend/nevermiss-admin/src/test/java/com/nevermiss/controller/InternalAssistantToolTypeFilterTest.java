package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.mapper.ExtractedItemMapper;
import com.nevermiss.model.vo.InternalToolItemVO;
import com.nevermiss.service.InternalToolScopeService;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 回归：助理的「查任务」与「查洞察」曾经共用同一条**无类型过滤**的查询，
 * 因此两者返回完全相同的集合——用户看到的任务与洞察内容互相重叠，
 * 模型也就只能给出重叠的答案。
 *
 * <p>修复要点是两端都必须按 {@code item_type} 过滤，且两个工具的过滤集合
 * 不能相交。这里断言**传给 mapper 的类型集合**，而不是"方法被调用过"：
 * 只断言后者无法发现两者传入同一集合。
 */
class InternalAssistantToolTypeFilterTest {

    private static final long ACCOUNT_ID = 900L;

    /** 记录每次调用收到的 itemTypes，用于断言过滤条件本身。 */
    private static final class RecordingMapper implements java.lang.reflect.InvocationHandler {
        final List<List<String>> calls = new ArrayList<>();

        @Override
        public Object invoke(Object proxy, java.lang.reflect.Method method, Object[] args) {
            if ("selectForAssistant".equals(method.getName())) {
                calls.add(List.copyOf((List<String>) args[1]));
                return List.<ExtractedItem>of();
            }
            throw new UnsupportedOperationException(method.getName());
        }

        ExtractedItemMapper asMapper() {
            return (ExtractedItemMapper) Proxy.newProxyInstance(
                    ExtractedItemMapper.class.getClassLoader(),
                    new Class<?>[]{ExtractedItemMapper.class},
                    this);
        }
    }

    private InternalAssistantToolController controller(RecordingMapper mapper,
                                                       InternalToolScopeService scope) {
        InternalAssistantToolController controller = new InternalAssistantToolController();
        ReflectionTestUtils.setField(controller, "extractedItemMapper", mapper.asMapper());
        ReflectionTestUtils.setField(controller, "internalToolScopeService", scope);
        return controller;
    }

    /** 作用域校验放行，返回请求的群组，避免在过滤前提前返回空列表。 */
    private InternalToolScopeService passThroughScope() {
        return (accountId, requested) -> requested == null ? List.of() : requested;
    }

    private RecordingMapper newMapper() {
        return new RecordingMapper();
    }

    @Test
    void tasksAndInsightsUseDisjointTypeFilters() {
        RecordingMapper mapper = newMapper();
        InternalAssistantToolController controller = controller(mapper, passThroughScope());

        controller.tasks(ACCOUNT_ID, List.of(10L), 20);
        controller.insights(ACCOUNT_ID, List.of(10L), 20);

        assertEquals(2, mapper.calls.size(), "两个工具都应查询一次");
        List<String> taskTypes = mapper.calls.get(0);
        List<String> insightTypes = mapper.calls.get(1);

        // 核心断言：两者不得相同——此前它们传的就是同一个"无过滤"查询。
        assertNotEquals(taskTypes, insightTypes,
                "任务与洞察必须使用不同的类型过滤，否则内容重叠");

        // 任务 = TASK + SCHEDULE；洞察 = INSIGHT。
        assertTrue(taskTypes.contains("TASK"), "任务查询必须含 TASK");
        assertTrue(taskTypes.contains("SCHEDULE"), "日程与任务同属一类");
        assertEquals(List.of("INSIGHT"), insightTypes);

        // 交集必须为空：一个条目不可能既是任务又是洞察。
        for (String type : taskTypes) {
            assertFalse(insightTypes.contains(type), "类型集合不得相交，冲突项: " + type);
        }
    }

    @Test
    void typeFilterIsNeverEmpty() {
        RecordingMapper mapper = newMapper();
        InternalAssistantToolController controller = controller(mapper, passThroughScope());

        controller.tasks(ACCOUNT_ID, List.of(10L), 20);
        controller.insights(ACCOUNT_ID, List.of(10L), 20);

        for (List<String> types : mapper.calls) {
            assertFalse(types.isEmpty(),
                    "空类型集合会让 SQL 的 IN () 失效或退化为全表，必须始终非空");
        }
    }

    @Test
    void emptyScopeShortCircuitsWithoutQuerying() {
        RecordingMapper mapper = newMapper();
        // 作用域为空 = 无可见群组：不得再查库（越权防线）。
        InternalAssistantToolController controller =
                controller(mapper, (accountId, requested) -> List.of());

        Result<List<InternalToolItemVO>> result = controller.tasks(ACCOUNT_ID, List.of(), 20);

        assertEquals(200, result.getCode());
        assertTrue(result.getData().isEmpty());
        assertTrue(mapper.calls.isEmpty(), "无可见范围时不得查询数据");
    }
}
