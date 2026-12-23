package com.nevermiss.listener;

import com.nevermiss.model.dto.AiBatchRequestDTO;
import com.nevermiss.model.entity.AiBatch;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.service.AiBatchService;
import com.nevermiss.service.AiHttpClientService;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.model.AiBatchClaim;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;

class AiTaskDispatchJobTest {

    @Test
    void dispatchFetchesPendingHistoryPerGroup() {
        State state = new State();
        state.pendingMessages = List.of(
                rawMessage(1L, 10L, "tenant-a", "msg-1", "需求文档周五前完成", LocalDateTime.parse("2026-07-12T09:00:00")),
                rawMessage(2L, 20L, "tenant-a", "msg-2", "修复登录问题", LocalDateTime.parse("2026-07-12T09:01:00"))
        );
        state.pendingItemsByGroup.put(10L, List.of(extractedItem(101L, 10L, "完成需求文档", "history-msg-1")));
        state.pendingItemsByGroup.put(20L, List.of(extractedItem(201L, 20L, "修复登录问题", "history-msg-2")));
        state.historyMessagesByGroup.put(10L, List.of(
                rawMessage(11L, 10L, "tenant-a", "history-msg-1", "张三周五前完成需求文档", LocalDateTime.parse("2026-07-11T09:00:00"))
        ));
        state.historyMessagesByGroup.put(20L, List.of(
                rawMessage(21L, 20L, "tenant-a", "history-msg-2", "李四负责修复登录问题", LocalDateTime.parse("2026-07-11T09:01:00"))
        ));

        job(state).dispatchPendingMessages();

        assertEquals(6, state.calls.size());
        assertEquals(2, state.calls.stream().filter(call -> call.startsWith("claim:")).count());
        assertEquals(2, state.calls.stream().filter(call -> call.startsWith("context:")).count());
        assertEquals(1, state.calls.stream().filter("history:10:30"::equals).count());
        assertEquals(1, state.calls.stream().filter("history:20:30"::equals).count());
        assertEquals(2, state.requests.size());
        assertEquals(101L, requestForGroup(state, 10L).getExtractedItems().getFirst().getId());
        assertEquals(201L, requestForGroup(state, 20L).getExtractedItems().getFirst().getId());
        assertEquals("history-msg-1", requestForGroup(state, 10L)
                .getExtractedItems().getFirst().getSourceMessages().getFirst().getMsgId());
        assertEquals("张三周五前完成需求文档", requestForGroup(state, 10L)
                .getExtractedItems().getFirst().getSourceMessages().getFirst().getContent());
    }

    private AiBatchRequestDTO requestForGroup(State state, Long groupId) {
        return state.requests.stream()
                .filter(request -> groupId.equals(request.getGroupId()))
                .findFirst()
                .orElseThrow();
    }

    private AiTaskDispatchJob job(State state) {
        AiTaskDispatchJob job = new AiTaskDispatchJob();
        ReflectionTestUtils.setField(job, "groupService", groupService(state));
        ReflectionTestUtils.setField(job, "aiBatchService", aiBatchService(state));
        ReflectionTestUtils.setField(job, "aiHttpClientService", aiHttpClientService(state));
        return job;
    }

    private GroupService groupService(State state) {
        return (GroupService) Proxy.newProxyInstance(
                GroupService.class.getClassLoader(),
                new Class<?>[]{GroupService.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "getPendingMessages" -> state.pendingMessages;
                    case "getPendingExtractedItems" -> {
                        Long groupId = (Long) args[0];
                        Integer limit = (Integer) args[1];
                        state.calls.add("history:" + groupId + ":" + limit);
                        yield state.pendingItemsByGroup.getOrDefault(groupId, List.of());
                    }
                    case "updateProcessedStatus" -> {
                        @SuppressWarnings("unchecked")
                        List<RawMessage> messages = (List<RawMessage>) args[0];
                        Integer processed = (Integer) args[1];
                        state.calls.add("status:" + messages.getFirst().getGroupId() + ":" + processed);
                        yield null;
                    }
                    case "getMessagesByMessageIds" -> state.historyMessagesByGroup.getOrDefault((Long) args[0], List.of());
                    case "getUserNameByOpenId" -> "张三";
                    case "toString" -> "GroupServiceFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private AiBatchService aiBatchService(State state) {
        return (AiBatchService) Proxy.newProxyInstance(
                AiBatchService.class.getClassLoader(),
                new Class<?>[]{AiBatchService.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "createAndClaim" -> {
                        String batchId = (String) args[0];
                        AiBatch batch = new AiBatch();
                        batch.setBatchId(batchId);
                        state.calls.add("claim:" + ((Long) args[2]));
                        yield new AiBatchClaim(batch, (List<RawMessage>) args[3]);
                    }
                    case "markContextReady" -> {
                        state.calls.add("context:" + args[0]);
                        yield null;
                    }
                    case "toString" -> "AiBatchServiceFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private AiHttpClientService aiHttpClientService(State state) {
        return (AiHttpClientService) Proxy.newProxyInstance(
                AiHttpClientService.class.getClassLoader(),
                new Class<?>[]{AiHttpClientService.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "callPythonAgentAsync" -> {
                        state.requests.add((AiBatchRequestDTO) args[0]);
                        yield null;
                    }
                    case "toString" -> "AiHttpClientServiceFake";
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

    private RawMessage rawMessage(Long id, Long groupId, String tenantId, String messageId, String text, LocalDateTime createdAt) {
        RawMessage message = new RawMessage();
        message.setId(id);
        message.setGroupId(groupId);
        message.setTenantId(tenantId);
        message.setMessageId(messageId);
        message.setText(text);
        message.setMessageType("text");
        message.setSenderOpenId("open-id");
        message.setCreatedAt(createdAt);
        return message;
    }

    private ExtractedItem extractedItem(Long id, Long groupId, String title, String sourceMessageId) {
        ExtractedItem item = new ExtractedItem();
        item.setId(id);
        item.setGroupId(groupId);
        item.setItemType("TASK");
        item.setTitle(title);
        item.setContent(title);
        item.setPriority("P1");
        item.setOwners(List.of("张三"));
        item.setSourceMsgIds(List.of(sourceMessageId));
        item.setStatus(0);
        return item;
    }

    private static class State {
        private List<RawMessage> pendingMessages = List.of();
        private final Map<Long, List<ExtractedItem>> pendingItemsByGroup = new HashMap<>();
        private final Map<Long, List<RawMessage>> historyMessagesByGroup = new HashMap<>();
        private final List<String> calls = new ArrayList<>();
        private final List<AiBatchRequestDTO> requests = new ArrayList<>();
    }
}
