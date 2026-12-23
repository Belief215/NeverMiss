package com.nevermiss.service.impl;

import cn.hutool.json.JSONUtil;
import com.nevermiss.model.dto.AiBatchRequestDTO;
import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import com.nevermiss.model.entity.AiBatch;
import com.nevermiss.model.entity.AiBatchOperation;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.model.mapper.AiBatchMapper;
import com.nevermiss.model.mapper.AiBatchOperationMapper;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.SysFileService;
import org.apache.commons.codec.digest.DigestUtils;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class AiBatchApplicationServiceImplTest {

    @Test
    void completedReplayFinalizesWithoutApplyingOperationsAgain() {
        State state = state("APPLYING");
        AiExtractedItemResultDTO result = result(0, null);
        state.batch.setResponseHash(responseHash(result));
        state.operations.add(operation(0, 0, null, result, "APPLIED", 901L));

        service(state).apply("batch-1", request(), List.of(result), messages());

        assertEquals(0, state.insertedOperations);
        assertEquals(0, state.applyCalls);
        assertEquals(0, state.fileInitializationCalls);
        assertEquals(1, state.processedStatusCalls);
        assertEquals(List.of("COMMITTED"), state.statusUpdates);
    }

    @Test
    void incompleteExistingOperationFailsClosed() {
        State state = state("APPLYING");
        AiExtractedItemResultDTO result = result(0, null);
        state.batch.setResponseHash(responseHash(result));
        state.operations.add(operation(0, 0, null, result, "PENDING", null));

        assertThrows(IllegalStateException.class,
                () -> service(state).apply("batch-1", request(), List.of(result), messages()));

        assertEquals(0, state.insertedOperations);
        assertEquals(0, state.applyCalls);
        assertEquals(0, state.processedStatusCalls);
    }

    @Test
    void differentResponseForBatchIsRejected() {
        State state = state("APPLYING");
        state.batch.setResponseHash(responseHash(result(0, null)));

        assertThrows(IllegalStateException.class,
                () -> service(state).apply("batch-1", request(), List.of(result(1, 901L)), messages()));

        assertEquals(0, state.insertedOperations);
        assertEquals(0, state.applyCalls);
        assertEquals(0, state.processedStatusCalls);
    }

    @Test
    void terminalBatchCannotBeApplied() {
        State state = state("DEAD_LETTER");

        assertThrows(IllegalStateException.class,
                () -> service(state).apply("batch-1", request(), Collections.emptyList(), messages()));

        assertEquals(0, state.applyCalls);
        assertEquals(0, state.processedStatusCalls);
    }

    @Test
    void freshBatchRecordsAndAppliesEachOperationOnce() {
        State state = state("INFER_REQUESTED");
        AiExtractedItemResultDTO result = result(0, null);
        ExtractedItem affectedItem = new ExtractedItem();
        affectedItem.setId(901L);
        state.affectedItems = List.of(affectedItem);

        service(state).apply("batch-1", request(), List.of(result), messages());

        assertEquals(1, state.insertedOperations);
        assertEquals(1, state.applyCalls);
        assertEquals(1, state.fileInitializationCalls);
        assertEquals(1, state.updatedOperations);
        assertEquals(1, state.processedStatusCalls);
        assertEquals(List.of("APPLYING", "COMMITTED"), state.statusUpdates);
    }

    private AiBatchApplicationServiceImpl service(State state) {
        AiBatchApplicationServiceImpl service = new AiBatchApplicationServiceImpl();
        ReflectionTestUtils.setField(service, "aiBatchMapper", aiBatchMapper(state));
        ReflectionTestUtils.setField(service, "aiBatchOperationMapper", aiBatchOperationMapper(state));
        ReflectionTestUtils.setField(service, "groupService", groupService(state));
        ReflectionTestUtils.setField(service, "sysFileService", sysFileService(state));
        return service;
    }

    private AiBatchMapper aiBatchMapper(State state) {
        return (AiBatchMapper) Proxy.newProxyInstance(
                AiBatchMapper.class.getClassLoader(),
                new Class<?>[]{AiBatchMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectByBatchId" -> state.batch;
                    case "updateStatus" -> {
                        state.statusUpdates.add((String) args[1]);
                        state.batch.setStatus((String) args[1]);
                        yield 1;
                    }
                    case "updateResponseHash" -> {
                        state.batch.setResponseHash((String) args[1]);
                        yield 1;
                    }
                    case "toString" -> "AiBatchMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private AiBatchOperationMapper aiBatchOperationMapper(State state) {
        return (AiBatchOperationMapper) Proxy.newProxyInstance(
                AiBatchOperationMapper.class.getClassLoader(),
                new Class<?>[]{AiBatchOperationMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectByBatchId" -> state.operations;
                    case "insert" -> {
                        state.insertedOperations++;
                        yield 1;
                    }
                    case "updateApplied" -> {
                        state.updatedOperations++;
                        yield 1;
                    }
                    case "toString" -> "AiBatchOperationMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private GroupService groupService(State state) {
        return (GroupService) Proxy.newProxyInstance(
                GroupService.class.getClassLoader(),
                new Class<?>[]{GroupService.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "applyAiExtractionResults" -> {
                        state.applyCalls++;
                        yield state.affectedItems;
                    }
                    case "updateProcessedStatus" -> {
                        state.processedStatusCalls++;
                        yield null;
                    }
                    case "toString" -> "GroupServiceFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private SysFileService sysFileService(State state) {
        return (SysFileService) Proxy.newProxyInstance(
                SysFileService.class.getClassLoader(),
                new Class<?>[]{SysFileService.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "initializeFilesForExtractedItems" -> {
                        state.fileInitializationCalls++;
                        yield null;
                    }
                    case "toString" -> "SysFileServiceFake";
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

    private State state(String status) {
        State state = new State();
        state.batch.setBatchId("batch-1");
        state.batch.setTenantId("tenant-a");
        state.batch.setGroupId(10L);
        state.batch.setStatus(status);
        return state;
    }

    private AiBatchRequestDTO request() {
        AiBatchRequestDTO request = new AiBatchRequestDTO();
        request.setGroupId(10L);
        request.setTenantId("tenant-a");
        return request;
    }

    private List<RawMessage> messages() {
        RawMessage message = new RawMessage();
        message.setId(11L);
        message.setMessageId("msg-1");
        return List.of(message);
    }

    private AiExtractedItemResultDTO result(Integer action, Long targetId) {
        AiExtractedItemResultDTO result = new AiExtractedItemResultDTO();
        result.setAction(action);
        result.setTargetId(targetId);
        result.setItemType("TASK");
        result.setTitle("接口联调");
        result.setContent("完成接口联调");
        result.setPriority("P1");
        result.setDueTime(LocalDateTime.parse("2026-07-12T18:00:00"));
        result.setAiReasoning("明确行动");
        result.setSourceMsgIds(List.of("msg-1"));
        result.setImportancePercentage(80);
        result.setFileCount(0);
        result.setOwners(List.of("张三"));
        return result;
    }

    private AiBatchOperation operation(int index,
                                       int action,
                                       Long targetId,
                                       AiExtractedItemResultDTO result,
                                       String status,
                                       Long resultItemId) {
        AiBatchOperation operation = new AiBatchOperation();
        operation.setOperationIndex(index);
        operation.setAction(action);
        operation.setTargetId(targetId);
        operation.setResultJson(JSONUtil.toJsonStr(result));
        operation.setStatus(status);
        operation.setResultItemId(resultItemId);
        return operation;
    }

    private String responseHash(AiExtractedItemResultDTO result) {
        return DigestUtils.sha256Hex(JSONUtil.toJsonStr(List.of(result)));
    }

    private static class State {
        private final AiBatch batch = new AiBatch();
        private final List<AiBatchOperation> operations = new ArrayList<>();
        private final List<String> statusUpdates = new ArrayList<>();
        private List<ExtractedItem> affectedItems = Collections.emptyList();
        private int insertedOperations;
        private int updatedOperations;
        private int applyCalls;
        private int fileInitializationCalls;
        private int processedStatusCalls;
    }
}
