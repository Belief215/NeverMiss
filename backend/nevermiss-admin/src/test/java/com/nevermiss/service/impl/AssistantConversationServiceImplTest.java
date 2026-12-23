package com.nevermiss.service.impl;

import com.nevermiss.common.BusinessException;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.entity.AssistantConversation;
import com.nevermiss.model.entity.AssistantMessage;
import com.nevermiss.model.mapper.AssistantConversationMapper;
import com.nevermiss.model.mapper.AssistantMessageMapper;
import com.nevermiss.model.vo.AssistantConversationVO;
import com.nevermiss.model.vo.AssistantMessageVO;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class AssistantConversationServiceImplTest {

    @Test
    void listConversationsReturnsOwnedRecords() {
        State state = new State();
        state.conversations.add(conversation("c1", 900L, "任务梳理"));
        AssistantConversationServiceImpl service = service(state);

        PageDTO<AssistantConversationVO> page = service.listConversations(900L, 1, 20);

        assertEquals(1, page.getRows().size());
        assertEquals("c1", page.getRows().get(0).getConversationId());
        assertEquals(1L, page.getTotal());
    }

    @Test
    void getMessagesRejectsConversationOwnedByAnotherAccount() {
        State state = new State();
        state.conversations.add(conversation("c1", 111L, "别人的会话"));
        AssistantConversationServiceImpl service = service(state);

        BusinessException ex = assertThrows(BusinessException.class,
                () -> service.getConversationMessages(900L, "c1"));
        assertTrue(String.valueOf(ex.getMessage()).contains("not found"));
    }

    @Test
    void deleteConversationRemovesMessagesAndRow() {
        State state = new State();
        state.conversations.add(conversation("c1", 900L, "任务梳理"));
        AssistantConversationServiceImpl service = service(state);

        service.deleteConversation(900L, "c1");

        assertEquals(1, state.deletedMessageConversationIds.size());
        assertEquals("c1", state.deletedMessageConversationIds.get(0));
        assertEquals(1, state.deletedConversationIds.size());
        assertTrue(state.conversations.isEmpty());
    }

    @Test
    void deleteConversationRejectsOtherAccount() {
        State state = new State();
        state.conversations.add(conversation("c1", 111L, "别人的会话"));
        AssistantConversationServiceImpl service = service(state);

        assertThrows(BusinessException.class, () -> service.deleteConversation(900L, "c1"));
        assertEquals(0, state.deletedMessageConversationIds.size());
    }

    @Test
    void recordExchangeCreatesConversationWithTruncatedTitle() {
        State state = new State();
        AssistantConversationServiceImpl service = service(state);

        String longQuestion = "这是一个非常长的问题标题需要被截断处理".repeat(3);
        service.recordExchange(900L, "c-new", "tenant-a", longQuestion, "回答", null, null, null);

        assertEquals(1, state.conversations.size());
        AssistantConversation created = state.conversations.get(0);
        assertEquals(2, created.getMessageCount());
        assertTrue(created.getTitle().length() <= 32);
        assertEquals(2, state.insertedMessages.size());
    }

    @Test
    void recordExchangeAppendsToExistingConversation() {
        State state = new State();
        state.conversations.add(conversation("c1", 900L, "已有会话"));
        state.conversations.get(0).setMessageCount(2);
        AssistantConversationServiceImpl service = service(state);

        service.recordExchange(900L, "c1", "tenant-a", "追问", "回答", null, null, null);

        assertEquals(1, state.conversations.size());
        assertEquals(4, state.conversations.get(0).getMessageCount());
    }

    @Test
    void getMessagesParsesCitationsJson() {
        State state = new State();
        state.conversations.add(conversation("c1", 900L, "任务梳理"));
        AssistantMessage message = new AssistantMessage();
        message.setId(1L);
        message.setConversationId("c1");
        message.setAccountId(900L);
        message.setRole("assistant");
        message.setContent("答案");
        message.setCitations("[{\"type\":\"task\",\"id\":\"1\",\"title\":\"任务A\"}]");
        state.messages.add(message);
        AssistantConversationServiceImpl service = service(state);

        List<AssistantMessageVO> messages = service.getConversationMessages(900L, "c1");

        assertEquals(1, messages.size());
        assertEquals(1, messages.get(0).getCitations().size());
        assertEquals("task", messages.get(0).getCitations().get(0).getType());
    }

    @Test
    void recordExchangePersistsReasoningAndDuration() {
        State state = new State();
        AssistantConversationServiceImpl service = service(state);

        service.recordExchange(900L, "c1", "tenant-a", "今天有什么任务？", "有 1 项。", "[]",
                "先查询今天的任务。", 3200);

        AssistantMessage assistant = state.insertedMessages.stream()
                .filter(m -> "assistant".equals(m.getRole()))
                .findFirst().orElseThrow();
        assertEquals("先查询今天的任务。", assistant.getReasoning());
        assertEquals(3200, assistant.getThinkingDurationMs());
        // The user message must not carry reasoning.
        AssistantMessage user = state.insertedMessages.stream()
                .filter(m -> "user".equals(m.getRole()))
                .findFirst().orElseThrow();
        assertEquals(null, user.getReasoning());
    }

    @Test
    void recordExchangeStoresNullReasoningWhenModelProducedNone() {
        State state = new State();
        AssistantConversationServiceImpl service = service(state);

        service.recordExchange(900L, "c1", "tenant-a", "问题", "回答", null, "   ", null);

        AssistantMessage assistant = state.insertedMessages.stream()
                .filter(m -> "assistant".equals(m.getRole()))
                .findFirst().orElseThrow();
        // Blank reasoning is normalised to null, so history can distinguish
        // "no chain-of-thought" from "empty chain-of-thought".
        assertEquals(null, assistant.getReasoning());
    }

    @Test
    void getMessagesReturnsReasoningForReplay() {
        State state = new State();
        state.conversations.add(conversation("c1", 900L, "任务梳理"));
        AssistantMessage message = new AssistantMessage();
        message.setId(1L);
        message.setConversationId("c1");
        message.setAccountId(900L);
        message.setRole("assistant");
        message.setContent("答案");
        message.setReasoning("这是真实思考链。");
        message.setThinkingDurationMs(2100);
        state.messages.add(message);
        AssistantConversationServiceImpl service = service(state);

        List<AssistantMessageVO> messages = service.getConversationMessages(900L, "c1");

        assertEquals(1, messages.size());
        assertEquals("这是真实思考链。", messages.get(0).getReasoning());
        assertEquals(2100, messages.get(0).getThinkingDurationMs());
    }

    @Test
    void getMessagesReturnsNullReasoningWhenAbsent() {
        State state = new State();
        state.conversations.add(conversation("c1", 900L, "任务梳理"));
        AssistantMessage message = new AssistantMessage();
        message.setId(1L);
        message.setConversationId("c1");
        message.setAccountId(900L);
        message.setRole("assistant");
        message.setContent("答案");
        state.messages.add(message);
        AssistantConversationServiceImpl service = service(state);

        List<AssistantMessageVO> messages = service.getConversationMessages(900L, "c1");

        assertEquals(null, messages.get(0).getReasoning());
    }

    private AssistantConversation conversation(String id, Long accountId, String title) {
        AssistantConversation c = new AssistantConversation();
        c.setId(1L);
        c.setConversationId(id);
        c.setAccountId(accountId);
        c.setTitle(title);
        c.setMessageCount(0);
        c.setLastMessageAt(LocalDateTime.now());
        return c;
    }

    private AssistantConversationServiceImpl service(State state) {
        AssistantConversationMapper convMapper = (AssistantConversationMapper) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{AssistantConversationMapper.class},
                (proxy, method, args) -> {
                    String name = method.getName();
                    if ("selectPageByAccount".equals(name)) {
                        Long accountId = (Long) args[0];
                        return state.conversations.stream()
                                .filter(c -> accountId.equals(c.getAccountId()))
                                .toList();
                    }
                    if ("countByAccount".equals(name)) {
                        Long accountId = (Long) args[0];
                        return (long) state.conversations.stream()
                                .filter(c -> accountId.equals(c.getAccountId()))
                                .count();
                    }
                    if ("selectOwned".equals(name)) {
                        String id = (String) args[0];
                        Long accountId = (Long) args[1];
                        return state.conversations.stream()
                                .filter(c -> id.equals(c.getConversationId()) && accountId.equals(c.getAccountId()))
                                .findFirst().orElse(null);
                    }
                    if ("insert".equals(name)) {
                        state.conversations.add((AssistantConversation) args[0]);
                        return 1;
                    }
                    if ("updateById".equals(name)) {
                        return 1;
                    }
                    if ("deleteById".equals(name)) {
                        Long id = (Long) args[0];
                        state.deletedConversationIds.add(id);
                        state.conversations.removeIf(c -> id.equals(c.getId()));
                        return 1;
                    }
                    return defaultValue(method.getReturnType());
                }
        );

        AssistantMessageMapper msgMapper = (AssistantMessageMapper) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{AssistantMessageMapper.class},
                (proxy, method, args) -> {
                    String name = method.getName();
                    if ("selectByConversation".equals(name)) {
                        String id = (String) args[0];
                        Long accountId = (Long) args[1];
                        return state.messages.stream()
                                .filter(m -> id.equals(m.getConversationId()) && accountId.equals(m.getAccountId()))
                                .toList();
                    }
                    if ("deleteByConversation".equals(name)) {
                        state.deletedMessageConversationIds.add((String) args[0]);
                        return 1;
                    }
                    if ("insert".equals(name)) {
                        state.insertedMessages.add((AssistantMessage) args[0]);
                        return 1;
                    }
                    return defaultValue(method.getReturnType());
                }
        );

        AssistantConversationServiceImpl service = new AssistantConversationServiceImpl();
        ReflectionTestUtils.setField(service, "conversationMapper", convMapper);
        ReflectionTestUtils.setField(service, "messageMapper", msgMapper);
        return service;
    }

    private Object defaultValue(Class<?> type) {
        if (!type.isPrimitive()) return null;
        if (type == boolean.class) return false;
        if (type == int.class) return 0;
        if (type == long.class) return 0L;
        return null;
    }

    private static class State {
        private final List<AssistantConversation> conversations = new ArrayList<>();
        private final List<AssistantMessage> messages = new ArrayList<>();
        private final List<String> deletedMessageConversationIds = new ArrayList<>();
        private final List<Long> deletedConversationIds = new ArrayList<>();
        private final List<AssistantMessage> insertedMessages = new ArrayList<>();
    }
}
