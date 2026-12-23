package com.nevermiss.service.impl;

import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.model.mapper.RawMessageMapper;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.time.LocalDateTime;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;

class GroupServiceAiHistoryContextTest {

    @Test
    void returnsExactSameGroupMessagesInChronologicalOrder() {
        Map<String, RawMessage> messages = new HashMap<>();
        messages.put("msg-late", rawMessage(2L, 10L, "msg-late", "后续消息", "2026-07-12T10:00:00"));
        messages.put("msg-early", rawMessage(1L, 10L, "msg-early", "原始任务", "2026-07-12T09:00:00"));
        messages.put("msg-other-group", rawMessage(3L, 20L, "msg-other-group", "其他群消息", "2026-07-12T08:00:00"));

        List<RawMessage> result = service(messages).getMessagesByMessageIds(
                10L,
                List.of("msg-late", "msg-other-group", "msg-early", "msg-early", "missing")
        );

        assertEquals(List.of("msg-early", "msg-late"), result.stream().map(RawMessage::getMessageId).toList());
    }

    private GroupServiceImpl service(Map<String, RawMessage> messages) {
        GroupServiceImpl service = new GroupServiceImpl();
        ReflectionTestUtils.setField(service, "rawMessageMapper", rawMessageMapper(messages));
        return service;
    }

    private RawMessageMapper rawMessageMapper(Map<String, RawMessage> messages) {
        return (RawMessageMapper) Proxy.newProxyInstance(
                RawMessageMapper.class.getClassLoader(),
                new Class<?>[]{RawMessageMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectByMessageId" -> messages.get((String) args[0]);
                    case "toString" -> "RawMessageMapperFake";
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

    private RawMessage rawMessage(Long id, Long groupId, String messageId, String text, String createdAt) {
        RawMessage message = new RawMessage();
        message.setId(id);
        message.setGroupId(groupId);
        message.setMessageId(messageId);
        message.setText(text);
        message.setCreatedAt(LocalDateTime.parse(createdAt));
        return message;
    }
}
